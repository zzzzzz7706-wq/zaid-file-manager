import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/file_service.dart';
import '../state/file_manager_controller.dart';

class FileDialogs {
  static Future<void> showNewItemDialog(
    BuildContext context,
    FileManagerController controller,
  ) async {
    final dirPath = controller.activeTab.path;
    if (dirPath.isEmpty) return;

    final nameCtrl = TextEditingController();
    bool isFolder = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('إنشاء جديد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: true,
                    label: Text('مجلد'),
                    icon: Icon(Icons.create_new_folder_rounded),
                  ),
                  ButtonSegment(
                    value: false,
                    label: Text('ملف'),
                    icon: Icon(Icons.note_add_rounded),
                  ),
                ],
                selected: {isFolder},
                onSelectionChanged: (s) => setState(() => isFolder = s.first),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: isFolder ? 'اسم المجلد' : 'اسم الملف (مثل notes.txt)',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                if (isFolder) {
                  await FileService.createFolder(dirPath, name);
                } else {
                  await FileService.createFile(dirPath, name);
                }
                if (ctx.mounted) Navigator.pop(ctx);
                await controller.refreshCurrentDir();
              },
              child: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> showRenameDialog(
    BuildContext context,
    FileItem item,
    VoidCallback onRenamed,
  ) async {
    final ctrl = TextEditingController(text: item.name);
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة تسمية'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'الاسم الجديد',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              final newName = ctrl.text.trim();
              if (newName.isEmpty || newName == item.name) return;
              try {
                await FileService.renameItem(item.path, newName);
                if (ctx.mounted) Navigator.pop(ctx);
                onRenamed();
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('تعذرت إعادة التسمية: $e')),
                  );
                }
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  static Future<void> showDeleteConfirmDialog(
    BuildContext context,
    FileManagerController controller,
    List<String> paths,
  ) async {
    bool permanent = !controller.useRecycleBin;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('حذف ${paths.length} عنصر'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                paths.length == 1
                    ? 'هل تريد حذف "${p.basename(paths.first)}"؟'
                    : 'هل تريد حذف ${paths.length} عناصر محددة؟',
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: permanent,
                onChanged: (v) => setState(() => permanent = v ?? false),
                title: const Text(
                  'حذف نهائي (بدون سلة المحذوفات)',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () async {
                Navigator.pop(ctx);
                await controller.deletePaths(paths, forcePermanent: permanent);
              },
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> showCompressDialog(
    BuildContext context,
    FileManagerController controller,
    List<String> paths,
  ) async {
    if (paths.isEmpty) return;
    final defaultName = paths.length == 1
        ? '${p.basenameWithoutExtension(paths.first)}.zip'
        : 'archive_${DateTime.now().millisecondsSinceEpoch}.zip';
    final ctrl = TextEditingController(text: defaultName);

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ضغط إلى ZIP'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'اسم الأرشيف',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              var name = ctrl.text.trim();
              if (name.isEmpty) return;
              if (!name.toLowerCase().endsWith('.zip')) name = '$name.zip';
              final outPath = p.join(p.dirname(paths.first), name);
              Navigator.pop(ctx);

              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('جاري ضغط الملفات...')),
                );
              }
              try {
                await FileService.compressToZip(paths, outPath);
                controller.clearSelection();
                await controller.refreshCurrentDir();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('تم إنشاء الأرشيف: $name')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('فشل الضغط: $e')),
                  );
                }
              }
            },
            child: const Text('ضغط'),
          ),
        ],
      ),
    );
  }

  static Future<void> showPropertiesDialog(
    BuildContext context,
    FileItem item,
  ) async {
    int? computedSize = item.isDirectory ? null : item.size;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          if (item.isDirectory && computedSize == null) {
            FileService.computeDirectorySize(item.path).then((val) {
              if (ctx.mounted) setState(() => computedSize = val);
            });
          }
          return AlertDialog(
            title: const Text('خصائص'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _propRow('الاسم', item.name),
                _propRow('النوع', item.isDirectory ? 'مجلد' : (item.extension.isEmpty ? 'ملف' : item.extension.toUpperCase())),
                _propRow(
                  'الحجم',
                  computedSize == null
                      ? 'جاري الحساب...'
                      : FormatUtils.formatSize(computedSize!),
                ),
                _propRow('التعديل', FormatUtils.formatDate(item.modified)),
                _propRow('المسار', item.path),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: item.path));
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('تم نسخ المسار')),
                  );
                },
                child: const Text('نسخ المسار'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              ),
            ],
          );
        },
      ),
    );
  }

  static Widget _propRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 65,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> showWifiServerDialog(
    BuildContext context,
    FileManagerController controller,
  ) async {
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final running = controller.wifiServer.isRunning;
          final url = controller.wifiServer.url;
          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.wifi_tethering_rounded, color: Color(0xFF00BFA5)),
                SizedBox(width: 8),
                Text('مشاركة الملفات عبر Wi-Fi'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تصفح وحمّل ملفات هاتفك من أي كمبيوتر أو هاتف آخر متصل بنفس شبكة Wi-Fi عبر المتصفح.',
                  style: TextStyle(fontSize: 13.5),
                ),
                const SizedBox(height: 16),
                if (running && url != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.green.withValues(alpha: 0.4)),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'الخادم يعمل — افتح الرابط التالي في المتصفح:',
                          style: TextStyle(fontSize: 12),
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          url,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.green,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else
                  const Text(
                    'الحالة: متوقف',
                    style: TextStyle(color: Colors.grey),
                  ),
              ],
            ),
            actions: [
              if (running && url != null)
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: url));
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(content: Text('تم نسخ الرابط')),
                    );
                  },
                  child: const Text('نسخ الرابط'),
                ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: running ? Colors.red : null,
                ),
                onPressed: () async {
                  if (running) {
                    await controller.wifiServer.stop();
                  } else {
                    await controller.wifiServer.start(controller.rootPath);
                  }
                  setState(() {});
                },
                child: Text(running ? 'إيقاف الخادم' : 'تشغيل الخادم'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إغلاق'),
              ),
            ],
          );
        },
      ),
    );
  }
}
