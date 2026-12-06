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
  List<InstalledAppInfo> _userApps = [];
  List<InstalledAppInfo> _systemApps = [];

  bool _loadingFiles = true;
  bool _loadingApps = true;
  bool _searchingApps = false;
  String _appQuery = '';
  final TextEditingController _appSearchCtrl = TextEditingController();
  final Set<String> _backingUpPackages = {};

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
    _load(forceRefresh: false);
  }

  @override
  void dispose() {
    _appSearchCtrl.dispose();
    super.dispose();
  }

  void _applyInstalledApps(List<InstalledAppInfo> allApps) {
    final users = <InstalledAppInfo>[];
    final systems = <InstalledAppInfo>[];
    for (final app in allApps) {
      if (app.isSystemApp) {
        systems.add(app);
      } else {
        users.add(app);
      }
    }
    _userApps = users;
    _systemApps = systems;
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (widget.category == FileCategory.apps) {
      final cachedApps = NativeChannel.cachedInstalledApps;
      if (!forceRefresh && cachedApps != null) {
        _applyInstalledApps(cachedApps);
        _loadingApps = false;
      } else {
        setState(() => _loadingApps = true);
      }
      setState(() => _loadingFiles = true);

      // Load installed apps & APK files concurrently in the background without blocking each other
      NativeChannel.getInstalledApps(forceRefresh: forceRefresh).then((apps) {
        if (!mounted) return;
        setState(() {
          _applyInstalledApps(apps);
          _loadingApps = false;
        });
      });

      AnalyzerService.scanCategory(
        widget.controller.rootPath,
        widget.category,
        ignoreNomedia: widget.controller.ignoreNomedia,
      ).then((files) {
        if (!mounted) return;
        setState(() {
          _files = files;
          _loadingFiles = false;
        });
      });
      return;
    }

    setState(() => _loadingFiles = true);
    final files = await AnalyzerService.scanCategory(
      widget.controller.rootPath,
      widget.category,
      ignoreNomedia: widget.controller.ignoreNomedia,
    );
    if (mounted) {
      setState(() {
        _files = files;
        _loadingFiles = false;
      });
    }
  }

  Future<void> _openFile(FileItem item, int index) async {
    widget.controller.recordHistory(item.path);
    if (item.isImage) {
      final imagePaths =
          _files.where((e) => e.isImage).map((e) => e.path).toList();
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
      final audioPaths =
          _files.where((e) => e.isAudio).map((e) => e.path).toList();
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
      final videoPaths =
          _files.where((e) => e.isVideo).map((e) => e.path).toList();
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

  Future<void> _backupSmartApp(InstalledAppInfo app) async {
    if (_backingUpPackages.contains(app.packageName)) return;
    setState(() => _backingUpPackages.add(app.packageName));
    try {
      final backupDir = p.join(widget.controller.rootPath, 'Backups', 'Apps');
      final savedPath = await NativeChannel.backupApp(
        packageName: app.packageName,
        destDir: backupDir,
      );
      if (mounted && savedPath != null && savedPath.isNotEmpty) {
        final fileName = p.basename(savedPath);
        final formatLabel = app.isSplitApk ? 'APKS (مجمّع)' : 'APK';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم النسخ الاحتياطي بصيغة $formatLabel إلى Backups/Apps/$fileName',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر نسخ التطبيق: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _backingUpPackages.remove(app.packageName));
      }
    }
  }

  List<InstalledAppInfo> _filterApps(List<InstalledAppInfo> source) {
    final q = _appQuery.trim().toLowerCase();
    if (q.isEmpty) return source;
    return source
        .where((a) =>
            a.name.toLowerCase().contains(q) ||
            a.packageName.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.category == FileCategory.apps) {
      final filteredUser = _filterApps(_userApps);
      final filteredSystem = _filterApps(_systemApps);

      return DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: _searchingApps
                ? TextField(
                    controller: _appSearchCtrl,
                    autofocus: true,
                    style: const TextStyle(color: Colors.white),
                    cursorColor: Colors.white,
                    decoration: const InputDecoration(
                      hintText: 'ابحث باسم التطبيق أو الحزمة...',
                      hintStyle: TextStyle(color: Colors.white70, fontSize: 14),
                      border: InputBorder.none,
                    ),
                    onChanged: (v) => setState(() => _appQuery = v),
                  )
                : Text(_title),
            actions: [
              IconButton(
                icon: Icon(_searchingApps
                    ? Icons.close_rounded
                    : Icons.search_rounded),
                tooltip: 'بحث في التطبيقات',
                onPressed: () {
                  setState(() {
                    _searchingApps = !_searchingApps;
                    if (!_searchingApps) {
                      _appQuery = '';
                      _appSearchCtrl.clear();
                    }
                  });
                },
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'تحديث القائمة',
                onPressed: () => _load(forceRefresh: true),
              ),
            ],
            bottom: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              indicatorColor: Colors.white,
              tabs: [
                Tab(
                  text: _loadingApps
                      ? 'تطبيقات المستخدم'
                      : 'تطبيقات المستخدم (${filteredUser.length})',
                ),
                Tab(
                  text: _loadingApps
                      ? 'تطبيقات النظام'
                      : 'تطبيقات النظام (${filteredSystem.length})',
                ),
                Tab(
                  text: _loadingFiles
                      ? 'ملفات APK'
                      : 'ملفات APK (${_files.length})',
                ),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _loadingApps
                  ? const Center(child: CircularProgressIndicator())
                  : _buildAppsList(filteredUser, isSystemTab: false),
              _loadingApps
                  ? const Center(child: CircularProgressIndicator())
                  : _buildAppsList(filteredSystem, isSystemTab: true),
              _loadingFiles
                  ? const Center(child: CircularProgressIndicator())
                  : _buildFileList(),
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
            onPressed: () => _load(forceRefresh: true),
          ),
        ],
      ),
      body: _loadingFiles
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
          title: Text(
            FormatUtils.toEnglishDigits(item.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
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
                await _load(forceRefresh: true);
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

  Widget _buildAppsList(
    List<InstalledAppInfo> apps, {
    required bool isSystemTab,
  }) {
    if (apps.isEmpty) {
      return Center(
        child: Text(
          isSystemTab ? 'لا توجد تطبيقات نظام مطابقة' : 'لا توجد تطبيقات مستخدم مطابقة',
          style: const TextStyle(color: Colors.grey),
        ),
      );
    }

    return ListView.separated(
      itemCount: apps.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, idx) {
        final app = apps[idx];
        final isBackingUp = _backingUpPackages.contains(app.packageName);
        final formatTag = app.isSplitApk ? 'APKS' : 'APK';

        return ListTile(
          leading: LazyAppIcon(packageName: app.packageName, size: 42),
          title: Text(
            FormatUtils.toEnglishDigits(app.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
          ),
          subtitle: Text(
            FormatUtils.toEnglishDigits(
              'v${app.versionName} • ${FormatUtils.formatSize(app.sizeBytes)} • $formatTag',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.8),
          ),
          trailing: isBackingUp
              ? const Padding(
                  padding: EdgeInsets.all(10),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  ),
                )
              : PopupMenuButton<String>(
                  onSelected: (val) async {
                    if (val == 'open') {
                      await NativeChannel.openApp(app.packageName);
                    } else if (val == 'backup') {
                      await _backupSmartApp(app);
                    } else if (val == 'share') {
                      if (app.isSplitApk) {
                        final backupDir = p.join(
                            widget.controller.rootPath, 'Backups', 'Apps');
                        setState(() => _backingUpPackages.add(app.packageName));
                        try {
                          final bundlePath = await NativeChannel.backupApp(
                            packageName: app.packageName,
                            destDir: backupDir,
                          );
                          if (bundlePath != null && bundlePath.isNotEmpty) {
                            await NativeChannel.shareFiles([bundlePath]);
                          }
                        } finally {
                          if (mounted) {
                            setState(
                                () => _backingUpPackages.remove(app.packageName));
                          }
                        }
                      } else {
                        await NativeChannel.shareFiles([app.apkPath]);
                      }
                    } else if (val == 'uninstall') {
                      await NativeChannel.uninstallApp(app.packageName);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'open',
                      child: Text('فتح التطبيق'),
                    ),
                    PopupMenuItem(
                      value: 'backup',
                      child: Text(
                        app.isSplitApk
                            ? 'نسخ احتياطي مجمّع (.apks)'
                            : 'نسخ احتياطي (.apk)',
                      ),
                    ),
                    PopupMenuItem(
                      value: 'share',
                      child: Text(
                        app.isSplitApk ? 'مشاركة حزمة (.apks)' : 'مشاركة (.apk)',
                      ),
                    ),
                    if (!isSystemTab)
                      const PopupMenuItem(
                        value: 'uninstall',
                        child: Text('إلغاء التثبيت'),
                      ),
                  ],
                ),
          onTap: () => NativeChannel.openApp(app.packageName),
        );
      },
    );
  }
}
