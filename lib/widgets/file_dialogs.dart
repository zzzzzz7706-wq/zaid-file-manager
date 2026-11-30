import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../screens/archive_viewer_screen.dart';
import '../services/file_service.dart';
import '../services/native_channel.dart';
import '../services/power_tools_service.dart';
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
                  labelText:
                      isFolder ? 'اسم المجلد' : 'اسم الملف (مثل notes.txt)',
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
                await controller.refreshAllLocalTabs();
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

  /// Exclusive Power Feature: Batch Rename multiple selected files at once!
  static Future<void> showBatchRenameDialog(
    BuildContext context,
    FileManagerController controller,
    List<String> paths,
  ) async {
    final prefixCtrl = TextEditingController();
    final suffixCtrl = TextEditingController();
    final findCtrl = TextEditingController();
    final replaceCtrl = TextEditingController();
    bool addNumbers = true;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('إعادة تسمية جماعية (${paths.length})'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: prefixCtrl,
                  decoration: const InputDecoration(
                    labelText: 'بادئة قبل الاسم (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: suffixCtrl,
                  decoration: const InputDecoration(
                    labelText: 'لاحقة بعد الاسم (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: findCtrl,
                  decoration: const InputDecoration(
                    labelText: 'بحث عن نص للاستبدال',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: replaceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'استبدال بـ',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: addNumbers,
                  onChanged: (v) => setState(() => addNumbers = v ?? true),
                  title: const Text('إضافة ترقيم تلقائي (_001, _002)',
                      style: TextStyle(fontSize: 13)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final count = await PowerToolsService.batchRename(
                  paths,
                  prefix: prefixCtrl.text,
                  suffix: suffixCtrl.text,
                  findText: findCtrl.text,
                  replaceText: replaceCtrl.text,
                  addNumbers: addNumbers,
                );
                controller.clearSelection();
                await controller.refreshAllLocalTabs();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('تمت إعادة تسمية $count عنصر بنجاح')),
                  );
                }
              },
              child: const Text('تطبيق'),
            ),
          ],
        ),
      ),
    );
  }

  /// ES-style Delete Confirm Dialog showing total file size (Image 4)
  static Future<void> showDeleteConfirmDialog(
    BuildContext context,
    FileManagerController controller,
    List<String> paths,
  ) async {
    bool useRecycle = controller.useRecycleBin;
    int totalBytes = 0;
    for (final path in paths) {
      try {
        if (FileSystemEntity.typeSync(path) == FileSystemEntityType.file) {
          totalBytes += File(path).lengthSync();
        }
      } catch (_) {}
    }

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(useRecycle ? 'نقل إلى سلة المحذوفات' : 'حذف نهائي'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                paths.length == 1
                    ? 'هل أنت متأكد من حذف "${p.basename(paths.first)}"؟'
                    : 'هل أنت متأكد من حذف ${paths.length} عناصر محددة؟',
              ),
              if (totalBytes > 0) ...[
                const SizedBox(height: 8),
                Text(
                  'الحجم: ${FormatUtils.formatSize(totalBytes)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ],
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: useRecycle,
                onChanged: (v) => setState(() => useRecycle = v ?? true),
                title: const Text(
                  'الانتقال إلى سلة المحذوفات',
                  style: TextStyle(fontSize: 13.5),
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
              style: FilledButton.styleFrom(
                backgroundColor: useRecycle
                    ? Theme.of(ctx).colorScheme.primary
                    : Colors.redAccent,
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await controller.deletePaths(paths,
                    forcePermanent: !useRecycle);
              },
              child: const Text('موافق'),
            ),
          ],
        ),
      ),
    );
  }

  /// ES-style Rich APK Properties & Content Inspector Dialog (Image 1)
  static Future<void> showApkDetailsDialog(
    BuildContext context,
    FileItem item,
  ) async {
    final details = await NativeChannel.getApkDetails(item.path);
    if (!context.mounted) return;
    if (details == null) {
      await NativeChannel.openFile(item.path);
      return;
    }

    final appName = details['appName'] as String? ?? item.name;
    final pkgName = details['packageName'] as String? ?? '';
    final verName = details['versionName'] as String? ?? '';
    final verCode = details['versionCode']?.toString() ?? '';
    final installedVer = details['installedVersion'] as String? ?? '';
    final sizeBytes = (details['sizeBytes'] as num?)?.toInt() ?? item.size;
    final iconPath = details['iconPath'] as String?;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('خصائص التطبيق (APK)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (iconPath != null && File(iconPath).existsSync())
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.file(File(iconPath), width: 52, height: 52),
                  )
                else
                  const Icon(Icons.android_rounded,
                      size: 48, color: Color(0xFF00BFA5)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            _propRow('الاسم', appName),
            _propRow('النسخة', '$verName ($verCode)'),
            if (installedVer.isNotEmpty) _propRow('المثبت حالياً', installedVer),
            _propRow('الحجم', FormatUtils.formatSize(sizeBytes)),
            if (pkgName.isNotEmpty) _propRow('الحزمة', pkgName),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ArchiveViewerScreen(archivePath: item.path),
                  ),
                );
              },
              icon: const Icon(Icons.folder_zip_rounded),
              label: const Text('استعراض محتوى APK'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              NativeChannel.shareFiles([item.path]);
            },
            child: const Text('مشاركة'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              NativeChannel.openFile(item.path);
            },
            child: const Text('تثبيت'),
          ),
        ],
      ),
    );
  }

  /// Password Vault Encryption / Decryption Dialog
  static Future<void> showEncryptDecryptDialog(
    BuildContext context,
    FileManagerController controller,
    FileItem item,
  ) async {
    final isLocked = item.extension == 'zlock';
    final passCtrl = TextEditingController();
    bool deleteOriginal = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(isLocked ? 'فك تشفير الملف' : 'تشفير الملف بكلمة مرور'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.name,
                style: const TextStyle(fontSize: 13, color: Colors.grey),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passCtrl,
                obscureText: true,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'كلمة المرور',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock_rounded),
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteOriginal,
                onChanged: (v) => setState(() => deleteOriginal = v ?? false),
                title: Text(
                  isLocked
                      ? 'حذف الملف المشفر بعد فك التشفير'
                      : 'حذف الملف الأصلي بعد التشفير',
                  style: const TextStyle(fontSize: 12.5),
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
                final pass = passCtrl.text;
                if (pass.isEmpty) return;
                Navigator.pop(ctx);
                try {
                  final out = isLocked
                      ? await PowerToolsService.decryptFile(item.path, pass)
                      : await PowerToolsService.encryptFile(item.path, pass);
                  if (deleteOriginal) {
                    await FileService.deletePermanently(item.path);
                  }
                  controller.clearSelection();
                  await controller.refreshAllLocalTabs();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isLocked
                            ? 'تم فك التشفير: ${p.basename(out)}'
                            : 'تم التشفير بنجاح: ${p.basename(out)}'),
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('خطأ: $e')),
                    );
                  }
                }
              },
              child: Text(isLocked ? 'فك التشفير' : 'تشفير'),
            ),
          ],
        ),
      ),
    );
  }

  /// Quick Copy To / Move To Destination Picker (Image 5)
  static Future<void> showCopyMoveToDialog(
    BuildContext context,
    FileManagerController controller,
    List<String> paths, {
    required bool isMove,
  }) async {
    final destinations = <String>{
      controller.rootPath,
      p.join(controller.rootPath, 'Download'),
      p.join(controller.rootPath, 'Documents'),
      p.join(controller.rootPath, 'DCIM'),
      p.join(controller.rootPath, 'Pictures'),
      ...controller.favorites,
    }.where((d) => Directory(d).existsSync()).toList();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isMove ? 'نقل إلى...' : 'نسخ إلى...'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: destinations.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, idx) {
              final dir = destinations[idx];
              return ListTile(
                dense: true,
                leading: const Icon(Icons.folder_rounded,
                    color: Color(0xFF4C9AFF)),
                title: Text(
                  dir == controller.rootPath
                      ? 'التخزين الداخلي'
                      : p.basename(dir),
                ),
                subtitle: Text(dir,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11)),
                onTap: () async {
                  Navigator.pop(ctx);
                  await FileService.copyOrMove(paths, dir, isMove: isMove);
                  controller.clearSelection();
                  await controller.refreshAllLocalTabs();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isMove
                            ? 'تم النقل إلى ${p.basename(dir)}'
                            : 'تم النسخ إلى ${p.basename(dir)}'),
                      ),
                    );
                  }
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
        ],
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
                await controller.refreshAllLocalTabs();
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
    String? signature;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          if (item.isDirectory && computedSize == null) {
            FileService.computeDirectorySize(item.path).then((val) {
              if (ctx.mounted) setState(() => computedSize = val);
            });
          }
          if (!item.isDirectory && signature == null) {
            signature = '...';
            PowerToolsService.computeFileSignature(item.path).then((val) {
              if (ctx.mounted) setState(() => signature = val);
            });
          }
          return AlertDialog(
            title: const Text('خصائص'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _propRow('الاسم', item.name),
                _propRow(
                  'النوع',
                  item.isDirectory
                      ? 'مجلد'
                      : (item.extension.isEmpty
                          ? 'ملف'
                          : item.extension.toUpperCase()),
                ),
                _propRow(
                  'الحجم',
                  computedSize == null
                      ? 'جاري الحساب...'
                      : FormatUtils.formatSize(computedSize!),
                ),
                _propRow('التعديل', FormatUtils.formatDate(item.modified)),
                _propRow('المسار', item.path),
                if (!item.isDirectory && signature != null)
                  _propRow('البصمة', signature!),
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
            width: 78,
            child: Text(
              '$label:',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
          Expanded(
            child: SelectableText(
              FormatUtils.toEnglishDigits(value),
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
                      border: Border.all(
                          color: Colors.green.withValues(alpha: 0.4)),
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
