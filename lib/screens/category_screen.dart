import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/analyzer_service.dart';
import '../services/native_channel.dart';
import '../state/file_manager_controller.dart';
import '../widgets/file_icon_widget.dart';
import 'archive_viewer_screen.dart';
import 'image_viewer_screen.dart';
import 'music_player_screen.dart';
import 'text_editor_screen.dart';
import 'video_player_screen.dart';

class CategoryScreen extends StatefulWidget {
  final FileManagerController controller;
  final FileCategory category;

  const CategoryScreen({
    super.key,
    required this.controller,
    required this.category,
  });

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  List<FileItem> _files = [];
  List<InstalledAppInfo> _installedApps = [];
  bool _loading = true;

  String get _title {
    switch (widget.category) {
      case FileCategory.images:
        return 'صور';
      case FileCategory.videos:
        return 'أفلام';
      case FileCategory.documents:
        return 'مستندات';
      case FileCategory.music:
        return 'موسيقى';
      case FileCategory.apps:
        return 'التطبيقات';
      case FileCategory.archives:
        return 'الملفات المضغوطة';
      case FileCategory.recent:
        return 'الملفات الأخيرة';
      case FileCategory.largeFiles:
        return 'الملفات الكبيرة';
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final files = await AnalyzerService.scanCategory(
      widget.controller.rootPath,
      widget.category,
      ignoreNomedia: widget.controller.ignoreNomedia,
    );
    List<InstalledAppInfo> apps = [];
    if (widget.category == FileCategory.apps) {
      apps = await NativeChannel.getInstalledApps();
    }
    if (mounted) {
      setState(() {
        _files = files;
        _installedApps = apps;
        _loading = false;
      });
    }
  }

  Future<void> _openFile(FileItem item, int index) async {
    widget.controller.recordHistory(item.path);
    if (item.isImage) {
      final imagePaths = _files.where((e) => e.isImage).map((e) => e.path).toList();
      final imgIdx = imagePaths.indexOf(item.path);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ImageViewerScreen(
            imagePaths: imagePaths,
            initialIndex: imgIdx < 0 ? 0 : imgIdx,
          ),
        ),
      );
    } else if (item.isAudio) {
      final audioPaths = _files.where((e) => e.isAudio).map((e) => e.path).toList();
      final audIdx = audioPaths.indexOf(item.path);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MusicPlayerScreen(
            audioPaths: audioPaths,
            initialIndex: audIdx < 0 ? 0 : audIdx,
          ),
        ),
      );
    } else if (item.isVideo) {
      final videoPaths = _files.where((e) => e.isVideo).map((e) => e.path).toList();
      final vidIdx = videoPaths.indexOf(item.path);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoPlayerScreen(
            videoPaths: videoPaths,
            initialIndex: vidIdx < 0 ? 0 : vidIdx,
          ),
        ),
      );
    } else if (item.isArchive) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ArchiveViewerScreen(archivePath: item.path),
        ),
      );
    } else if (item.isTextEditable) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TextEditorScreen(
            filePath: item.path,
            defaultDirectory: p.dirname(item.path),
          ),
        ),
      );
    } else {
      await NativeChannel.openFile(item.path);
    }
  }

  Future<void> _backupApk(InstalledAppInfo app) async {
    try {
      final backupDir =
          Directory(p.join(widget.controller.rootPath, 'Backups', 'Apps'));
      if (!await backupDir.exists()) {
        await backupDir.create(recursive: true);
      }
      final safeName =
          app.name.replaceAll(RegExp(r'[^\w\u0600-\u06FF\-\.]'), '_');
      final dest = p.join(backupDir.path, '${safeName}_${app.versionName}.apk');
      await File(app.apkPath).copy(dest);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم نسخ APK إلى Backups/Apps/${p.basename(dest)}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر نسخ التطبيق: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.category == FileCategory.apps) {
      return DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_title),
            bottom: const TabBar(
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              indicatorColor: Colors.white,
              tabs: [
                Tab(text: 'التطبيقات المثبتة'),
                Tab(text: 'ملفات APK'),
              ],
            ),
          ),
          body: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  children: [
                    _buildInstalledAppsList(),
                    _buildFileList(),
                  ],
                ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('$_title (${_files.length})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : widget.category == FileCategory.images
              ? _buildImagesGrid()
              : _buildFileList(),
    );
  }

  Widget _buildImagesGrid() {
    if (_files.isEmpty) {
      return const Center(child: Text('لا توجد صور'));
    }
    return GridView.builder(
      padding: const EdgeInsets.all(6),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      itemCount: _files.length,
      itemBuilder: (context, idx) {
        final item = _files[idx];
        return GestureDetector(
          onTap: () => _openFile(item, idx),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image(
              image: ResizeImage(FileImage(File(item.path)), width: 220),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                color: Colors.grey.shade200,
                child: const Icon(Icons.broken_image_rounded),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFileList() {
    if (_files.isEmpty) {
      return const Center(child: Text('لا توجد ملفات في هذا التصنيف'));
    }
    return ListView.separated(
      itemCount: _files.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, idx) {
        final item = _files[idx];
        return ListTile(
          leading: FileIconWidget(item: item, size: 42),
          title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            '${FormatUtils.formatSize(item.size)}  •  ${FormatUtils.formatShortDate(item.modified)}',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: PopupMenuButton<String>(
            onSelected: (val) async {
              if (val == 'share') {
                await NativeChannel.shareFiles([item.path]);
              } else if (val == 'folder') {
                Navigator.pop(context);
                await widget.controller.openLocalPath(p.dirname(item.path));
              } else if (val == 'delete') {
                await widget.controller.deletePaths([item.path]);
                await _load();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'share', child: Text('مشاركة')),
              PopupMenuItem(value: 'folder', child: Text('فتح المجلد الحاوي')),
              PopupMenuItem(value: 'delete', child: Text('حذف')),
            ],
          ),
          onTap: () => _openFile(item, idx),
        );
      },
    );
  }

  Widget _buildInstalledAppsList() {
    if (_installedApps.isEmpty) {
      return const Center(child: Text('لا توجد تطبيقات مستخدم'));
    }
    return ListView.separated(
      itemCount: _installedApps.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, idx) {
        final app = _installedApps[idx];
        return ListTile(
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFF00BFA5).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.android_rounded, color: Color(0xFF00BFA5)),
          ),
          title: Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            'v${app.versionName} • ${FormatUtils.formatSize(app.sizeBytes)}',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: PopupMenuButton<String>(
            onSelected: (val) async {
              if (val == 'open') {
                await NativeChannel.openApp(app.packageName);
              } else if (val == 'backup') {
                await _backupApk(app);
              } else if (val == 'share') {
                await NativeChannel.shareFiles([app.apkPath]);
              } else if (val == 'uninstall') {
                await NativeChannel.uninstallApp(app.packageName);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'open', child: Text('فتح التطبيق')),
              PopupMenuItem(value: 'backup', child: Text('استخراج APK (نسخ احتياطي)')),
              PopupMenuItem(value: 'share', child: Text('مشاركة APK')),
              PopupMenuItem(value: 'uninstall', child: Text('إلغاء التثبيت')),
            ],
          ),
          onTap: () => NativeChannel.openApp(app.packageName),
        );
      },
    );
  }
}
