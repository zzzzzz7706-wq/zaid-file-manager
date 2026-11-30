import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../services/analyzer_service.dart';
import '../services/file_service.dart';
import '../services/native_channel.dart';
import '../state/file_manager_controller.dart';
import '../widgets/file_icon_widget.dart';

class StorageAnalyzerScreen extends StatefulWidget {
  final FileManagerController controller;
  final void Function(String folderPath) onOpenFolder;

  const StorageAnalyzerScreen({
    super.key,
    required this.controller,
    required this.onOpenFolder,
  });

  @override
  State<StorageAnalyzerScreen> createState() => _StorageAnalyzerScreenState();
}

class _StorageAnalyzerScreenState extends State<StorageAnalyzerScreen> {
  AnalysisReport? _report;
  bool _loading = true;
  bool _cleaning = false;

  @override
  void initState() {
    super.initState();
    _analyze();
  }

  Future<void> _analyze() async {
    setState(() => _loading = true);
    final report =
        await AnalyzerService.analyzeStorage(widget.controller.rootPath);
    if (mounted) {
      setState(() {
        _report = report;
        _loading = false;
      });
    }
  }

  Future<void> _cleanJunk() async {
    final r = _report;
    if (r == null) return;
    if (r.junkFiles.isEmpty && r.emptyFolders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('جهازك نظيف بالفعل! لا توجد مخلفات.')),
      );
      return;
    }
    setState(() => _cleaning = true);
    int removedFiles = 0;
    int removedDirs = 0;
    for (final f in r.junkFiles) {
      try {
        await FileService.deletePermanently(f);
        removedFiles++;
      } catch (_) {}
    }
    for (final d in r.emptyFolders) {
      try {
        await FileService.deletePermanently(d);
        removedDirs++;
      } catch (_) {}
    }
    await widget.controller.refreshCurrentDir();
    await _analyze();
    if (mounted) {
      setState(() => _cleaning = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'تم التنظيف: $removedFiles ملف مؤقت و $removedDirs مجلد فارغ'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = widget.controller.storageInfo;
    final r = _report;

    return Scaffold(
      appBar: AppBar(
        title: const Text('محلل المساحة والمنظف'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _analyze,
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text('جاري تحليل مساحة التخزين...'),
                ],
              ),
            )
          : r == null
              ? const Center(child: Text('تعذر تحليل المساحة'))
              : ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    // Summary card
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'التخزين الداخلي',
                                  style: TextStyle(
                                      fontSize: 16, fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  '${storage.usedPercentInt}%',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: storage.usedPercent > 0.85
                                        ? Colors.redAccent
                                        : Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: storage.usedPercent,
                                minHeight: 10,
                                backgroundColor: Colors.grey.withValues(alpha: 0.2),
                                color: storage.usedPercent > 0.85
                                    ? Colors.redAccent
                                    : Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'المستخدم: ${FormatUtils.formatSize(storage.usedBytes)} من ${FormatUtils.formatSize(storage.totalBytes)}  •  المتاح: ${FormatUtils.formatSize(storage.freeBytes)}',
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Junk Cleaner Card
                    Card(
                      child: ListTile(
                        leading: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFF00BFA5).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.cleaning_services_rounded,
                              color: Color(0xFF00BFA5)),
                        ),
                        title: const Text('تنظيف المخلفات والمجلدات الفارغة',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          '${r.junkFiles.length} ملف مؤقت (${FormatUtils.formatSize(r.junkBytes)}) • ${r.emptyFolders.length} مجلد فارغ',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: FilledButton(
                          onPressed: _cleaning ? null : _cleanJunk,
                          child: _cleaning
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('تنظيف'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Category breakdown
                    const Text('توزيع الملفات',
                        style: TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            _catBar('أفلام وفيديو', r.videosBytes,
                                r.totalScannedBytes, const Color(0xFF9C27B0)),
                            _catBar('صور', r.imagesBytes, r.totalScannedBytes,
                                const Color(0xFFFFB300)),
                            _catBar('مستندات', r.documentsBytes,
                                r.totalScannedBytes, const Color(0xFF2196F3)),
                            _catBar('موسيقى وصوت', r.audioBytes,
                                r.totalScannedBytes, const Color(0xFFE91E63)),
                            _catBar('ملفات مضغوطة', r.archivesBytes,
                                r.totalScannedBytes, const Color(0xFF795548)),
                            _catBar('ملفات APK', r.apksBytes,
                                r.totalScannedBytes, const Color(0xFF00BFA5)),
                            _catBar('أخرى', r.otherBytes, r.totalScannedBytes,
                                Colors.blueGrey),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Largest folders
                    const Text('أكبر المجلدات',
                        style: TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Card(
                      child: Column(
                        children: r.topFolders.take(12).map((f) {
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.folder_rounded,
                                color: Color(0xFF56A0FF), size: 32),
                            title: Text(f.name,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text('${f.fileCount} ملف',
                                style: const TextStyle(fontSize: 11.5)),
                            trailing: Text(
                              FormatUtils.formatSize(f.sizeBytes),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                            onTap: () {
                              Navigator.pop(context);
                              widget.onOpenFolder(f.path);
                            },
                          );
                        }).toList(),
                      ),
                    ),

                    if (r.largeFiles.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      const Text('ملفات كبيرة (> 30 MB)',
                          style: TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Card(
                        child: Column(
                          children: r.largeFiles.take(15).map((file) {
                            return ListTile(
                              dense: true,
                              leading: FileIconWidget(item: file, size: 38),
                              title: Text(file.name,
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                FormatUtils.formatSize(file.size),
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    color: Colors.redAccent),
                                onPressed: () async {
                                  await widget.controller
                                      .deletePaths([file.path]);
                                  await _analyze();
                                },
                              ),
                              onTap: () => NativeChannel.openFile(file.path),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ],
                ),
    );
  }

  Widget _catBar(String label, int bytes, int total, Color color) {
    final pct = total > 0 ? (bytes / total).clamp(0.0, 1.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration:
                        BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text(label, style: const TextStyle(fontSize: 13)),
                ],
              ),
              Text(
                FormatUtils.formatSize(bytes),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 5,
              color: color,
              backgroundColor: color.withValues(alpha: 0.14),
            ),
          ),
        ],
      ),
    );
  }
}
