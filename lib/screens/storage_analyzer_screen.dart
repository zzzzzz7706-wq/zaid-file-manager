import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/analyzer_service.dart';
import '../services/file_service.dart';
import '../services/native_channel.dart';
import '../services/recycle_service.dart';
import '../state/file_manager_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/file_dialogs.dart';
import '../widgets/file_icon_widget.dart';
import 'archive_viewer_screen.dart';
import 'image_viewer_screen.dart';
import 'music_player_screen.dart';
import 'text_editor_screen.dart';
import 'video_player_screen.dart';

enum _AnalyzerViewTab {
  allFiles,
  largeFiles,
  overview,
}

enum _NodeFilter {
  all,
  foldersOnly,
  filesOnly,
  over100Mb,
}

class StorageAnalyzerScreen extends StatefulWidget {
  final FileManagerController controller;
  final void Function(String folderPath) onOpenFolder;
  final String? initialPath;

  const StorageAnalyzerScreen({
    super.key,
    required this.controller,
    required this.onOpenFolder,
    this.initialPath,
  });

  @override
  State<StorageAnalyzerScreen> createState() => _StorageAnalyzerScreenState();
}

class _StorageAnalyzerScreenState extends State<StorageAnalyzerScreen> {
  late String _volumeRoot;
  AnalysisReport? _report;
  DiskTreeNode? _currentNode;
  ScanProgress? _scanProgress;
  bool _loading = true;
  bool _cleaning = false;

  _AnalyzerViewTab _activeView = _AnalyzerViewTab.allFiles;
  _NodeFilter _nodeFilter = _NodeFilter.all;
  bool _searching = false;
  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  final Set<String> _selectedPaths = {};
  final ScrollController _scrollController = ScrollController();
  final Map<String, double> _scrollOffsets = {};

  @override
  void initState() {
    super.initState();
    _volumeRoot = _resolveVolumeRoot(widget.initialPath);
    _analyze(forceRefresh: false);
  }

  String _resolveVolumeRoot(String? target) {
    if (target != null && target.isNotEmpty) {
      for (final vol in widget.controller.storageVolumes) {
        if (target == vol.rootPath || target.startsWith('${vol.rootPath}/')) {
          return vol.rootPath;
        }
      }
    }
    return widget.controller.rootPath;
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  StorageInfo get _currentVolumeInfo {
    for (final v in widget.controller.storageVolumes) {
      if (v.rootPath == _volumeRoot) return v;
    }
    return widget.controller.storageInfo;
  }

  Future<void> _analyze({required bool forceRefresh}) async {
    setState(() {
      _loading = true;
      _selectedPaths.clear();
    });

    final prevPath = _currentNode?.path ?? widget.initialPath ?? _volumeRoot;
    final report = await AnalyzerService.analyzeStorage(
      _volumeRoot,
      showHidden: widget.controller.showHiddenFiles || true,
      forceRefresh: forceRefresh,
      onProgress: (prog) {
        if (mounted) {
          setState(() => _scanProgress = prog);
        }
      },
    );

    if (!mounted) return;
    final targetNode =
        AnalyzerService.findNodeByPath(report.rootNode, prevPath) ??
            report.rootNode;

    setState(() {
      _report = report;
      _currentNode = targetNode;
      _loading = false;
    });
  }

  bool get _isSelectionMode => _selectedPaths.isNotEmpty;

  List<DiskTreeNode> get _visibleChildren {
    final cur = _currentNode;
    if (cur == null) return const [];
    Iterable<DiskTreeNode> list = cur.children;

    if (!widget.controller.showHiddenFiles) {
      list = list.where((n) => !n.name.startsWith('.'));
    }

    switch (_nodeFilter) {
      case _NodeFilter.all:
        break;
      case _NodeFilter.foldersOnly:
        list = list.where((n) => n.isDirectory);
        break;
      case _NodeFilter.filesOnly:
        list = list.where((n) => !n.isDirectory);
        break;
      case _NodeFilter.over100Mb:
        list = list.where((n) => n.sizeBytes >= 100 * 1024 * 1024);
        break;
    }

    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((n) => n.name.toLowerCase().contains(q));
    }

    return list.toList();
  }

  int get _selectedTotalBytes {
    final r = _report;
    if (r == null || _selectedPaths.isEmpty) return 0;
    int sum = 0;
    for (final path in _selectedPaths) {
      final node = AnalyzerService.findNodeByPath(r.rootNode, path);
      if (node != null) sum += node.sizeBytes;
    }
    return sum;
  }

  void _toggleSelect(String path) {
    setState(() {
      if (_selectedPaths.contains(path)) {
        _selectedPaths.remove(path);
      } else {
        _selectedPaths.add(path);
      }
    });
  }

  List<String> get _currentSelectablePaths {
    if (_activeView == _AnalyzerViewTab.largeFiles) {
      return _report?.largeFiles.map((e) => e.path).toList() ?? const [];
    }
    return _visibleChildren.map((e) => e.path).toList();
  }

  void _selectAllVisible() {
    final paths = _currentSelectablePaths;
    setState(() {
      if (paths.isNotEmpty && _selectedPaths.length >= paths.length) {
        _selectedPaths.clear();
      } else {
        _selectedPaths
          ..clear()
          ..addAll(paths);
      }
    });
  }

  void _invertSelectionVisible() {
    final paths = _currentSelectablePaths;
    setState(() {
      for (final pth in paths) {
        if (_selectedPaths.contains(pth)) {
          _selectedPaths.remove(pth);
        } else {
          _selectedPaths.add(pth);
        }
      }
    });
  }

  void _navigateToNode(DiskTreeNode target) {
    final cur = _currentNode;
    if (cur != null && _scrollController.hasClients) {
      _scrollOffsets[cur.path] = _scrollController.offset;
    }
    setState(() {
      _selectedPaths.clear();
      _currentNode = target;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final saved = _scrollOffsets[target.path] ?? 0.0;
      final maxExt = _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo(saved.clamp(0.0, maxExt));
    });
  }

  bool _handleBack() {
    if (_isSelectionMode) {
      setState(() => _selectedPaths.clear());
      return false;
    }
    if (_searching) {
      setState(() {
        _searching = false;
        _searchQuery = '';
        _searchCtrl.clear();
      });
      return false;
    }
    if (_activeView != _AnalyzerViewTab.allFiles) {
      setState(() => _activeView = _AnalyzerViewTab.allFiles);
      return false;
    }
    final cur = _currentNode;
    final r = _report;
    if (cur != null && r != null && cur.path != r.rootNode.path) {
      final parentPath = p.dirname(cur.path);
      final parentNode =
          AnalyzerService.findNodeByPath(r.rootNode, parentPath) ?? r.rootNode;
      _navigateToNode(parentNode);
      return false;
    }
    return true;
  }

  Future<void> _openFileNode(DiskTreeNode node, List<DiskTreeNode> siblings) async {
    final item = node.toFileItem();
    widget.controller.recordHistory(item.path);

    if (item.isImage) {
      final imgs = siblings
          .where((e) => !e.isDirectory && e.toFileItem().isImage)
          .map((e) => e.path)
          .toList();
      final idx = imgs.indexOf(item.path);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ImageViewerScreen(
            imagePaths: imgs.isEmpty ? [item.path] : imgs,
            initialIndex: idx < 0 ? 0 : idx,
          ),
        ),
      );
      return;
    }
    if (item.isVideo) {
      final vids = siblings
          .where((e) => !e.isDirectory && e.toFileItem().isVideo)
          .map((e) => e.path)
          .toList();
      final idx = vids.indexOf(item.path);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoPlayerScreen(
            videoPaths: vids.isEmpty ? [item.path] : vids,
            initialIndex: idx < 0 ? 0 : idx,
          ),
        ),
      );
      return;
    }
    if (item.isAudio) {
      final auds = siblings
          .where((e) => !e.isDirectory && e.toFileItem().isAudio)
          .map((e) => e.path)
          .toList();
      final idx = auds.indexOf(item.path);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MusicPlayerScreen(
            audioPaths: auds.isEmpty ? [item.path] : auds,
            initialIndex: idx < 0 ? 0 : idx,
          ),
        ),
      );
      return;
    }
    if (item.isApk) {
      await FileDialogs.showApkDetailsDialog(context, item);
      return;
    }
    if (item.isArchive) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ArchiveViewerScreen(archivePath: item.path),
        ),
      );
      return;
    }
    if (item.isTextEditable) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TextEditorScreen(
            filePath: item.path,
            defaultDirectory: p.dirname(item.path),
          ),
        ),
      );
      return;
    }
    await NativeChannel.openFile(item.path);
  }

  Future<void> _confirmDeleteSelected() async {
    if (_selectedPaths.isEmpty || _report == null) return;
    final paths = _selectedPaths.toList();
    final freedLabel = FormatUtils.formatSize(_selectedTotalBytes);
    bool permanent = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('تأكيد المسح وتفريغ المساحة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'سيتم مسح ${paths.length} عنصر وتفريغ مساحة قدرها ($freedLabel).',
                style: const TextStyle(fontSize: 13.5),
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: permanent,
                onChanged: (v) => setDlgState(() => permanent = v ?? true),
                title: const Text('حذف نهائي لتفريغ المساحة فوراً'),
                subtitle: const Text('إلغاء التحديد ينقلها إلى سلة المحذوفات'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('مسح الآن'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    if (permanent) {
      await NativeChannel.startFileOperation(op: 'delete', sources: paths);
    } else {
      await RecycleService.moveToRecycleBin(_volumeRoot, paths);
    }

    AnalyzerService.removePathsFromReport(_report!, paths.toSet());
    setState(() {
      _selectedPaths.clear();
    });
    await widget.controller.refreshPermissionAndStorage();
    await widget.controller.refreshAllLocalTabs();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            permanent
                ? 'جاري المسح وتفريغ ($freedLabel)...'
                : 'تم النقل إلى سلة المحذوفات',
          ),
        ),
      );
    }
  }

  Future<void> _copyOrMoveSelected({required bool isMove}) async {
    if (_selectedPaths.isEmpty || _report == null) return;
    final paths = _selectedPaths.toList();
    final dest = await _pickDestinationFolder();
    if (dest == null || !mounted) return;

    await NativeChannel.startFileOperation(
      op: isMove ? 'move' : 'copy',
      sources: paths,
      dest: dest,
    );

    if (isMove) {
      AnalyzerService.removePathsFromReport(_report!, paths.toSet());
      AnalyzerService.invalidateCache(_volumeRoot);
    }
    setState(() => _selectedPaths.clear());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isMove
                ? 'بدأ نقل ${paths.length} عنصر إلى ${p.basename(dest)}'
                : 'بدأ نسخ ${paths.length} عنصر إلى ${p.basename(dest)}',
          ),
        ),
      );
    }
  }

  Future<String?> _pickDestinationFolder() async {
    String browseDir = _volumeRoot;
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final node = _report != null
              ? AnalyzerService.findNodeByPath(_report!.rootNode, browseDir)
              : null;
          final subDirs =
              node?.children.where((c) => c.isDirectory).toList() ?? [];

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.68,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      if (browseDir != _volumeRoot)
                        IconButton(
                          icon: const Icon(Icons.arrow_back_rounded),
                          onPressed: () {
                            setSheetState(() {
                              browseDir = p.dirname(browseDir);
                            });
                          },
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'اختر المجلد الوجهة',
                              style: TextStyle(
                                  fontSize: 15.5, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              browseDir,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  fontSize: 11.5, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => Navigator.pop(ctx, browseDir),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('هنا'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: subDirs.isEmpty
                      ? const Center(
                          child: Text('لا توجد مجلدات فرعية هنا',
                              style: TextStyle(color: Colors.grey)),
                        )
                      : ListView.separated(
                          itemCount: subDirs.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final d = subDirs[i];
                            return ListTile(
                              dense: true,
                              leading: const Icon(Icons.folder_rounded,
                                  color: Color(0xFF4BA3FF), size: 30),
                              title: Text(FormatUtils.toEnglishDigits(d.name)),
                              subtitle: Text(
                                FormatUtils.formatSize(d.sizeBytes),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onTap: () =>
                                  setSheetState(() => browseDir = d.path),
                              trailing: TextButton(
                                onPressed: () => Navigator.pop(ctx, d.path),
                                child: const Text('اختيار'),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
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
    await widget.controller.refreshPermissionAndStorage();
    await widget.controller.refreshAllLocalTabs();
    await _analyze(forceRefresh: true);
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
    final canPopRoute = !_isSelectionMode &&
        !_searching &&
        _activeView == _AnalyzerViewTab.allFiles &&
        (_currentNode == null ||
            _report == null ||
            _currentNode!.path == _report!.rootNode.path);

    return PopScope(
      canPop: canPopRoute,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBack();
        }
      },
      child: Scaffold(
        appBar: _isSelectionMode
            ? _buildSelectionAppBar(context)
            : _buildNormalAppBar(context),
        body: _loading
            ? _buildScanningBody(context)
            : _report == null || _currentNode == null
                ? const Center(child: Text('تعذر تحليل المساحة'))
                : Column(
                    children: [
                      _buildModeSwitcherBar(context),
                      Expanded(
                        child: _activeView == _AnalyzerViewTab.allFiles
                            ? _buildAllFilesTreeBody(context)
                            : _activeView == _AnalyzerViewTab.largeFiles
                                ? _buildLargeFilesBody(context)
                                : _buildOverviewCleanerBody(context),
                      ),
                      _isSelectionMode
                          ? _buildSelectionBottomBar(context)
                          : _buildStorageSummaryBottomBar(context),
                    ],
                  ),
      ),
    );
  }

  PreferredSizeWidget _buildNormalAppBar(BuildContext context) {
    final volumes = widget.controller.storageVolumes;
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () {
          if (_handleBack()) {
            Navigator.pop(context);
          }
        },
      ),
      title: _searching
          ? TextField(
              controller: _searchCtrl,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 15),
              decoration: const InputDecoration(
                hintText: 'ابحث داخل هذا المجلد...',
                hintStyle: TextStyle(color: Colors.white70, fontSize: 14),
                border: InputBorder.none,
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            )
          : Row(
              children: [
                const Text('كافة الملفات'),
                if (volumes.length > 1) ...[
                  const SizedBox(width: 8),
                  PopupMenuButton<String>(
                    tooltip: 'تبديل وحدة التخزين',
                    onSelected: (root) {
                      if (root != _volumeRoot) {
                        setState(() {
                          _volumeRoot = root;
                          _currentNode = null;
                        });
                        _analyze(forceRefresh: false);
                      }
                    },
                    itemBuilder: (_) => volumes
                        .map(
                          (v) => PopupMenuItem<String>(
                            value: v.rootPath,
                            child: Text(
                                '${v.label} (${FormatUtils.formatSize(v.totalBytes)})'),
                          ),
                        )
                        .toList(),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _currentVolumeInfo.label,
                            style: const TextStyle(
                                fontSize: 11, color: Colors.white),
                          ),
                          const Icon(Icons.arrow_drop_down_rounded,
                              size: 16, color: Colors.white),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
      actions: [
        if (_activeView == _AnalyzerViewTab.allFiles)
          IconButton(
            icon: Icon(
                _searching ? Icons.close_rounded : Icons.search_rounded),
            tooltip: 'تصفية سريعة',
            onPressed: () {
              setState(() {
                _searching = !_searching;
                if (!_searching) {
                  _searchQuery = '';
                  _searchCtrl.clear();
                }
              });
            },
          ),
        IconButton(
          icon: const Icon(Icons.folder_open_rounded),
          tooltip: 'فتح المجلد الحالي في المستعرض',
          onPressed: _currentNode == null
              ? null
              : () {
                  final path = _currentNode!.path;
                  Navigator.pop(context);
                  widget.onOpenFolder(path);
                },
        ),
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'إعادة فحص المساحة',
          onPressed: _loading ? null : () => _analyze(forceRefresh: true),
        ),
      ],
    );
  }

  PreferredSizeWidget _buildSelectionAppBar(BuildContext context) {
    final visible = _currentSelectablePaths;
    final allSelected =
        visible.isNotEmpty && _selectedPaths.length >= visible.length;
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close_rounded),
        onPressed: () => setState(() => _selectedPaths.clear()),
      ),
      titleSpacing: 4,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_selectedPaths.length} محدد',
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
          ),
          Text(
            FormatUtils.formatSize(_selectedTotalBytes),
            style: const TextStyle(fontSize: 11.5, color: Colors.white70),
          ),
        ],
      ),
      actions: [
        InkWell(
          onTap: _invertSelectionVisible,
          borderRadius: BorderRadius.circular(8),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.flip_to_back_rounded, size: 20),
                Text('عكس التحديد', style: TextStyle(fontSize: 10)),
              ],
            ),
          ),
        ),
        InkWell(
          onTap: _selectAllVisible,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  allSelected
                      ? Icons.deselect_rounded
                      : Icons.select_all_rounded,
                  size: 20,
                ),
                const Text('تحديد الكل', style: TextStyle(fontSize: 10)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildScanningBody(BuildContext context) {
    final prog = _scanProgress;
    final primary = Theme.of(context).colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 58,
              height: 58,
              child: CircularProgressIndicator(
                strokeWidth: 4,
                color: primary,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'جاري تحليل أحجام المجلدات والملفات...',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (prog != null) ...[
              Text(
                '${prog.scannedFiles} ملف  •  ${prog.scannedFolders} مجلد  •  ${FormatUtils.formatSize(prog.scannedBytes)}',
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: primary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                prog.currentFolder,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 11.5, color: Colors.grey),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildModeSwitcherBar(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;
    final r = _report;

    Widget tabBtn(_AnalyzerViewTab tab, IconData icon, String label) {
      final active = _activeView == tab;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() {
            _selectedPaths.clear();
            _activeView = tab;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: active ? primary : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: active
                      ? Colors.white
                      : (isDark ? Colors.white70 : Colors.black54),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: active ? FontWeight.bold : FontWeight.w600,
                      color: active
                          ? Colors.white
                          : (isDark ? Colors.white70 : Colors.black87),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF151A22) : const Color(0xFFF3F6FA),
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white10 : Colors.grey.shade300,
            width: 0.7,
          ),
        ),
      ),
      child: Row(
        children: [
          tabBtn(_AnalyzerViewTab.allFiles, Icons.account_tree_rounded,
              'شجرة الأحجام'),
          const SizedBox(width: 6),
          tabBtn(
              _AnalyzerViewTab.largeFiles,
              Icons.insert_drive_file_rounded,
              'أكبر الملفات (${r?.largeFiles.length ?? 0})'),
          const SizedBox(width: 6),
          tabBtn(_AnalyzerViewTab.overview, Icons.pie_chart_rounded,
              'التوزيع والمنظف'),
        ],
      ),
    );
  }

  Widget _buildAllFilesTreeBody(BuildContext context) {
    final cur = _currentNode!;
    final r = _report!;
    final items = _visibleChildren;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalStorageBytes = _currentVolumeInfo.totalBytes > 0
        ? _currentVolumeInfo.totalBytes
        : (r.rootNode.sizeBytes > 0 ? r.rootNode.sizeBytes : 1);
    final parentBytes = cur.sizeBytes > 0 ? cur.sizeBytes : 1;
    final folderColor =
        AppTheme.metaOf(widget.controller.themePreset).folderColor;

    return Column(
      children: [
        _buildBreadcrumbAndFilterBar(context, r.rootNode, cur),
        _buildEsColumnHeader(context, isDark),
        Expanded(
          child: items.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.folder_open_rounded,
                          size: 56, color: Colors.grey),
                      SizedBox(height: 8),
                      Text('لا توجد عناصر مطابقة هنا',
                          style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                )
              : ListView.separated(
                  controller: _scrollController,
                  itemCount: items.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    thickness: 0.7,
                    color: isDark ? Colors.white12 : const Color(0xFFE5EAF0),
                  ),
                  itemBuilder: (context, idx) {
                    final node = items[idx];
                    return _buildProportionalSizeRow(
                      context: context,
                      node: node,
                      siblings: items,
                      parentBytes: parentBytes,
                      totalStorageBytes: totalStorageBytes,
                      folderColor: folderColor,
                      isDark: isDark,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildBreadcrumbAndFilterBar(
    BuildContext context,
    DiskTreeNode root,
    DiskTreeNode cur,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;

    final List<(String label, String path)> crumbs = [(root.name, root.path)];
    if (cur.path.startsWith('${root.path}/')) {
      final rel = cur.path.substring(root.path.length + 1);
      final parts = rel.split('/').where((s) => s.isNotEmpty).toList();
      String acc = root.path;
      for (final seg in parts) {
        acc = '$acc/$seg';
        crumbs.add((seg, acc));
      }
    }

    Widget filterPill(_NodeFilter f, String text) {
      final selected = _nodeFilter == f;
      return Padding(
        padding: const EdgeInsets.only(left: 4),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _nodeFilter = f),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: selected
                  ? primary.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? primary
                    : (isDark ? Colors.white24 : Colors.grey.shade300),
                width: 0.9,
              ),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 10.8,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected
                    ? primary
                    : (isDark ? Colors.white70 : Colors.black54),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF181E27) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white10 : Colors.grey.shade200,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 26,
            child: Row(
              children: [
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: crumbs.length,
                      separatorBuilder: (_, __) => const Center(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 3),
                          child: Icon(Icons.chevron_right_rounded,
                              size: 16, color: Colors.grey),
                        ),
                      ),
                      itemBuilder: (_, idx) {
                        final item = crumbs[idx];
                        final isLast = idx == crumbs.length - 1;
                        return InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () {
                            final target = AnalyzerService.findNodeByPath(
                                root, item.$2);
                            if (target != null) _navigateToNode(target);
                          },
                          child: Center(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                FormatUtils.toEnglishDigits(item.$1),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isLast
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: isLast ? primary : Colors.grey,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    FormatUtils.formatSize(cur.sizeBytes),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                filterPill(_NodeFilter.all, 'الكل (${cur.children.length})'),
                filterPill(_NodeFilter.foldersOnly, 'مجلدات'),
                filterPill(_NodeFilter.filesOnly, 'ملفات'),
                filterPill(_NodeFilter.over100Mb, '+100 MB'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEsColumnHeader(BuildContext context, bool isDark) {
    final labelStyle = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: isDark ? Colors.white60 : const Color(0xFF657384),
    );
    return Container(
      height: 29,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141920) : const Color(0xFFF7F9FC),
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white12 : const Color(0xFFE0E6EE),
          ),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 58),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: 36,
                  child: Text('الحجم', style: labelStyle),
                ),
                Expanded(
                  flex: 28,
                  child: Text('ملف / SD', style: labelStyle),
                ),
                Expanded(
                  flex: 36,
                  child: Text('مجلد / ملف', style: labelStyle),
                ),
              ],
            ),
          ),
          const SizedBox(width: 46),
        ],
      ),
    );
  }

  Widget _buildProportionalSizeRow({
    required BuildContext context,
    required DiskTreeNode node,
    required List<DiskTreeNode> siblings,
    required int parentBytes,
    required int totalStorageBytes,
    required Color folderColor,
    required bool isDark,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    final selected = _selectedPaths.contains(node.path);
    final fraction = (node.sizeBytes / parentBytes).clamp(0.0, 1.0);
    final sdPct = (node.sizeBytes * 100.0 / totalStorageBytes).clamp(0.0, 100.0);
    final pctStr = '${sdPct.toStringAsFixed(2)}%';
    final countStr = node.isDirectory
        ? '${node.folderCount} / ${node.fileCount}'
        : '0 / 1';
    final displayName = FormatUtils.toEnglishDigits(node.name);
    final nameDir = FormatUtils.hasArabic(displayName)
        ? TextDirection.rtl
        : TextDirection.ltr;

    final barFillColor = isDark
        ? (fraction >= 0.35
            ? const Color(0xFF1D4678).withValues(alpha: 0.72)
            : const Color(0xFF17365C).withValues(alpha: 0.62))
        : (fraction >= 0.35
            ? const Color(0xFFC2E2FF)
            : const Color(0xFFD6ECFF));

    final spineColor = fraction >= 0.35
        ? const Color(0xFF1976D2)
        : const Color(0xFF4BA3FF);

    return Material(
      color: selected
          ? primary.withValues(alpha: isDark ? 0.24 : 0.14)
          : (isDark ? const Color(0xFF11161D) : Colors.white),
      child: InkWell(
        onTap: () {
          if (_isSelectionMode) {
            _toggleSelect(node.path);
          } else if (node.isDirectory) {
            _navigateToNode(node);
          } else {
            _openFileNode(node, siblings);
          }
        },
        onLongPress: () => _toggleSelect(node.path),
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              // Leading File / Folder Icon (Right side in RTL)
              SizedBox(
                width: 58,
                child: Center(
                  child: FileIconWidget(
                    item: node.toFileItem(),
                    size: 42,
                    folderColor: folderColor,
                  ),
                ),
              ),

              // Center Data Area with ES Proportional Fill Bar behind it!
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Proportional background bar starting from the left spine (next to checkbox column)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final maxW = constraints.maxWidth;
                        return TweenAnimationBuilder<double>(
                          key: ValueKey('bar_${node.path}'),
                          tween: Tween(begin: 0.0, end: fraction),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          builder: (context, val, _) {
                            final barW = (maxW * val).clamp(0.0, maxW);
                            return Align(
                              alignment: Alignment.centerLeft,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 3.0,
                                    height: double.infinity,
                                    color: spineColor,
                                  ),
                                  if (barW > 3.0)
                                    Container(
                                      width: barW - 3.0,
                                      height: double.infinity,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.centerLeft,
                                          end: Alignment.centerRight,
                                          colors: [
                                            barFillColor,
                                            barFillColor.withValues(
                                                alpha: isDark ? 0.30 : 0.55),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),

                    // Foreground Name + 3 Aligned Columns
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 7, 4, 6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: nameDir,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF101824),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                flex: 36,
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    FormatUtils.formatSize(node.sizeBytes),
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF37475A),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 28,
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    pctStr,
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontSize: 11.8,
                                      color: isDark
                                          ? Colors.white60
                                          : const Color(0xFF5A6B7C),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 36,
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    countStr,
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontSize: 11.8,
                                      color: isDark
                                          ? Colors.white60
                                          : const Color(0xFF5A6B7C),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Left Selection Circle Column (1-tap selects immediately just like ES!)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _toggleSelect(node.path),
                child: Container(
                  width: 46,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(
                        color: isDark
                            ? Colors.white10
                            : const Color(0xFFEAF0F6),
                        width: 1,
                      ),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: _isSelectionMode
                      ? AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: selected ? primary : Colors.transparent,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? primary
                                  : Colors.grey.shade400,
                              width: 1.7,
                            ),
                          ),
                          child: selected
                              ? const Icon(Icons.check_rounded,
                                  size: 15, color: Colors.white)
                              : null,
                        )
                      : Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white24
                                : const Color(0xFFC5CED8),
                            shape: BoxShape.circle,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLargeFilesBody(BuildContext context) {
    final r = _report!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalBytes = _currentVolumeInfo.totalBytes > 0
        ? _currentVolumeInfo.totalBytes
        : (r.rootNode.sizeBytes > 0 ? r.rootNode.sizeBytes : 1);

    if (r.largeFiles.isEmpty) {
      return const Center(
        child: Text('لا توجد ملفات ضخمة (> 25 MB) على وحدة التخزين',
            style: TextStyle(color: Colors.grey)),
      );
    }

    final maxFileBytes =
        r.largeFiles.first.size > 0 ? r.largeFiles.first.size : 1;

    return ListView.separated(
      itemCount: r.largeFiles.length,
      separatorBuilder: (_, __) => Divider(
        height: 1,
        color: isDark ? Colors.white12 : const Color(0xFFE5EAF0),
      ),
      itemBuilder: (context, idx) {
        final f = r.largeFiles[idx];
        final node = DiskTreeNode(
          name: f.name,
          path: f.path,
          isDirectory: false,
          sizeBytes: f.size,
          fileCount: 1,
          folderCount: 0,
          modified: f.modified,
          extension: f.extension,
          children: const [],
        );
        return _buildProportionalSizeRow(
          context: context,
          node: node,
          siblings: const [],
          parentBytes: maxFileBytes,
          totalStorageBytes: totalBytes,
          folderColor:
              AppTheme.metaOf(widget.controller.themePreset).folderColor,
          isDark: isDark,
        );
      },
    );
  }

  Widget _buildOverviewCleanerBody(BuildContext context) {
    final storage = _currentVolumeInfo;
    final r = _report!;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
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
                style: TextStyle(fontWeight: FontWeight.w700)),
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
        const Text('توزيع المساحة حسب النوع',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                _catBar('أفلام وفيديو', r.videosBytes, r.totalScannedBytes,
                    const Color(0xFF9C27B0)),
                _catBar('صور', r.imagesBytes, r.totalScannedBytes,
                    const Color(0xFFFFB300)),
                _catBar('مستندات', r.documentsBytes, r.totalScannedBytes,
                    const Color(0xFF2196F3)),
                _catBar('موسيقى وصوت', r.audioBytes, r.totalScannedBytes,
                    const Color(0xFFE91E63)),
                _catBar('ملفات مضغوطة', r.archivesBytes, r.totalScannedBytes,
                    const Color(0xFF795548)),
                _catBar('ملفات APK', r.apksBytes, r.totalScannedBytes,
                    const Color(0xFF00BFA5)),
                _catBar('أخرى وبيانات التطبيقات', r.otherBytes,
                    r.totalScannedBytes, Colors.blueGrey),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'إحصائيات الفحص الكامل (${storage.label})',
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _statBadge('إجمالي الملفات', '${r.rootNode.fileCount}',
                    Icons.insert_drive_file_outlined),
                _statBadge('إجمالي المجلدات', '${r.rootNode.folderCount}',
                    Icons.folder_outlined),
                _statBadge('المفحوص', FormatUtils.formatSize(r.rootNode.sizeBytes),
                    Icons.data_usage_rounded),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statBadge(String label, String value, IconData icon) {
    final primary = Theme.of(context).colorScheme.primary;
    return Column(
      children: [
        Icon(icon, color: primary, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
        ),
        Text(label, style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
      ],
    );
  }

  Widget _buildStorageSummaryBottomBar(BuildContext context) {
    final storage = _currentVolumeInfo;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final usedPct = storage.usedPercent.clamp(0.0, 1.0);

    return Material(
      elevation: 6,
      color: isDark ? const Color(0xFF171C24) : const Color(0xFFECEFF3),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 4,
              child: Row(
                children: [
                  Expanded(
                    flex: (usedPct * 1000).round().clamp(1, 1000),
                    child: Container(
                      color: usedPct > 0.85
                          ? const Color(0xFFE53935)
                          : const Color(0xFF1B74E4),
                    ),
                  ),
                  Expanded(
                    flex: ((1.0 - usedPct) * 1000).round().clamp(1, 1000),
                    child: Container(
                      color: const Color(0xFF43A047).withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _bottomMetric(
                    'الإجمالي: ',
                    FormatUtils.formatSize(storage.totalBytes),
                    const Color(0xFF1976D2),
                  ),
                  _bottomMetric(
                    'مستخدم: ',
                    FormatUtils.formatSize(storage.usedBytes),
                    const Color(0xFFD32F2F),
                  ),
                  _bottomMetric(
                    'متاح: ',
                    FormatUtils.formatSize(storage.freeBytes),
                    const Color(0xFF2E7D32),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomMetric(String label, String val, Color color) {
    return Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: RichText(
          text: TextSpan(
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
            children: [
              TextSpan(text: label),
              TextSpan(text: val),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionBottomBar(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).colorScheme.primary;

    Widget actionItem(IconData icon, String label, VoidCallback onTap,
        {Color? color}) {
      final c = color ?? (isDark ? Colors.white : const Color(0xFF2B3542));
      return Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 22, color: c),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: c,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      elevation: 10,
      color: isDark ? const Color(0xFF1A212E) : Colors.white,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: isDark ? Colors.white12 : Colors.grey.shade200,
              ),
            ),
          ),
          child: Row(
            children: [
              actionItem(
                Icons.drive_file_move_outlined,
                'نقل إلى',
                () => _copyOrMoveSelected(isMove: true),
                color: primary,
              ),
              actionItem(
                Icons.file_copy_outlined,
                'نسخ إلى',
                () => _copyOrMoveSelected(isMove: false),
              ),
              actionItem(
                Icons.share_outlined,
                'مشاركة',
                () {
                  final list = _selectedPaths.toList();
                  NativeChannel.shareFiles(list);
                },
              ),
              actionItem(
                Icons.delete_outline_rounded,
                'مسح',
                _confirmDeleteSelected,
                color: Colors.redAccent,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _catBar(String label, int bytes, int total, Color color) {
    final pct = total > 0 ? (bytes / total).clamp(0.0, 1.0) : 0.0;
    final pctText = '${(pct * 100).toStringAsFixed(1)}%';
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
                '${FormatUtils.formatSize(bytes)}  ($pctText)',
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 6,
              color: color,
              backgroundColor: color.withValues(alpha: 0.14),
            ),
          ),
        ],
      ),
    );
  }
}
