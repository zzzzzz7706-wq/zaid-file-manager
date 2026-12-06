import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../services/native_channel.dart';
import '../state/file_manager_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/file_dialogs.dart';
import '../widgets/file_icon_widget.dart';
import '../widgets/open_with_dialog.dart';
import '../widgets/theme_background.dart';
import 'archive_viewer_screen.dart';
import 'image_viewer_screen.dart';
import 'music_player_screen.dart';
import 'text_editor_screen.dart';
import 'video_player_screen.dart';

class FileBrowserScreen extends StatefulWidget {
  final FileManagerController controller;
  final TabItem tab;

  const FileBrowserScreen({
    super.key,
    required this.controller,
    required this.tab,
  });

  @override
  State<FileBrowserScreen> createState() => _FileBrowserScreenState();
}

class _FileBrowserScreenState extends State<FileBrowserScreen>
    with AutomaticKeepAliveClientMixin {
  bool _isDragging = false;
  final ScrollController _scrollController = ScrollController();
  final Map<String, double> _scrollOffsets = {};
  String _lastRenderedPath = '';
  bool _pendingScrollRestore = false;

  @override
  bool get wantKeepAlive => true;

  FileManagerController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _lastRenderedPath = widget.tab.path;
    _scrollController.addListener(_recordScrollOffset);
  }

  void _recordScrollOffset() {
    if (_scrollController.hasClients && !_pendingScrollRestore) {
      _scrollOffsets[widget.tab.path] = _scrollController.offset;
    }
  }

  void _scheduleScrollRestore(String targetPath) {
    _pendingScrollRestore = true;
    final saved = _scrollOffsets[targetPath] ?? 0.0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scrollController.hasClients) {
        final max = _scrollController.position.maxScrollExtent;
        _scrollController.jumpTo(saved.clamp(0.0, max));
      }
      _pendingScrollRestore = false;
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_recordScrollOffset);
    _scrollController.dispose();
    super.dispose();
  }

  List<AppHandlerOption> _builtInHandlersFor(FileItem item) {
    final list = <AppHandlerOption>[];
    if (item.isImage) {
      list.add(const AppHandlerOption(
        key: 'builtin:image',
        label: 'عارض الصور المدمج',
        icon: Icons.photo_rounded,
        iconColor: Color(0xFFFFB300),
      ));
    }
    if (item.isVideo) {
      list.add(const AppHandlerOption(
        key: 'builtin:video',
        label: 'مشغل الفيديو المدمج',
        icon: Icons.play_circle_fill_rounded,
        iconColor: Color(0xFF9C27B0),
      ));
    }
    if (item.isAudio) {
      list.add(const AppHandlerOption(
        key: 'builtin:audio',
        label: 'مشغل الموسيقى المدمج',
        icon: Icons.music_note_rounded,
        iconColor: Color(0xFFE91E63),
      ));
    }
    if (item.isApk) {
      list.add(const AppHandlerOption(
        key: 'builtin:apk',
        label: 'خصائص ومثبت APK',
        icon: Icons.android_rounded,
        iconColor: Color(0xFF00BFA5),
      ));
      list.add(const AppHandlerOption(
        key: 'builtin:archive',
        label: 'استعراض محتوى APK',
        icon: Icons.folder_zip_rounded,
        iconColor: Color(0xFF795548),
      ));
    }
    if (item.isArchive) {
      list.add(const AppHandlerOption(
        key: 'builtin:archive',
        label: 'مستعرض الملفات المضغوطة',
        icon: Icons.folder_zip_rounded,
        iconColor: Color(0xFF795548),
      ));
    }
    if (item.isTextEditable) {
      list.add(const AppHandlerOption(
        key: 'builtin:text',
        label: 'محرر النص المدمج',
        icon: Icons.edit_note_rounded,
        iconColor: Color(0xFF1E88E5),
      ));
    }
    list.add(const AppHandlerOption(
      key: 'builtin:hex',
      label: 'عارض Hex / فحص ثنائي',
      icon: Icons.memory_rounded,
      iconColor: Color(0xFF455A64),
    ));
    return list;
  }

  Future<void> _executeHandler(
    BuildContext context,
    FileItem item,
    String handlerKey,
  ) async {
    final dirItems = c.itemsForTab(widget.tab);
    if (handlerKey == 'builtin:image') {
      final images = dirItems
          .where((e) => !e.isDirectory && e.isImage)
          .map((e) => e.path)
          .toList();
      final idx = images.indexOf(item.path);
      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ImageViewerScreen(
              imagePaths: images,
              initialIndex: idx < 0 ? 0 : idx,
            ),
          ),
        );
      }
      return;
    }
    if (handlerKey == 'builtin:audio') {
      final audios = dirItems
          .where((e) => !e.isDirectory && e.isAudio)
          .map((e) => e.path)
          .toList();
      final idx = audios.indexOf(item.path);
      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MusicPlayerScreen(
              audioPaths: audios,
              initialIndex: idx < 0 ? 0 : idx,
            ),
          ),
        );
      }
      return;
    }
    if (handlerKey == 'builtin:video') {
      final videos = dirItems
          .where((e) => !e.isDirectory && e.isVideo)
          .map((e) => e.path)
          .toList();
      final idx = videos.indexOf(item.path);
      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VideoPlayerScreen(
              videoPaths: videos,
              initialIndex: idx < 0 ? 0 : idx,
            ),
          ),
        );
      }
      return;
    }
    if (handlerKey == 'builtin:apk') {
      if (context.mounted) {
        await FileDialogs.showApkDetailsDialog(context, item);
      }
      return;
    }
    if (handlerKey == 'builtin:archive') {
      if (context.mounted) {
        final extracted = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => ArchiveViewerScreen(archivePath: item.path),
          ),
        );
        if (extracted == true) {
          await c.refreshAllLocalTabs();
        }
      }
      return;
    }
    if (handlerKey == 'builtin:text' || handlerKey == 'builtin:hex') {
      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TextEditorScreen(
              filePath: item.path,
              defaultDirectory: widget.tab.path,
              startInHexMode: handlerKey == 'builtin:hex',
            ),
          ),
        );
        await c.refreshAllLocalTabs();
      }
      return;
    }
    if (handlerKey.startsWith('ext:')) {
      final parts = handlerKey.substring(4).split('/');
      if (parts.length == 2) {
        await NativeChannel.openFileWithApp(
          path: item.path,
          packageName: parts[0],
          activityName: parts[1],
        );
        return;
      }
    }
    await NativeChannel.openFile(item.path);
  }

  Future<void> _openWithChooser(BuildContext context, FileItem item) async {
    final builtIns = _builtInHandlersFor(item);
    final res = await OpenWithDialog.show(
      context,
      item: item,
      builtInOptions: builtIns,
    );
    if (res == null || !context.mounted) return;
    if (res.always && item.extension.isNotEmpty) {
      await c.setDefaultAppForExt(item.extension, res.option.key);
    }
    if (!context.mounted) return;
    await _executeHandler(context, item, res.option.key);
  }

  Future<void> _onItemTap(BuildContext context, FileItem item) async {
    if (c.isSelectionMode) {
      c.toggleSelect(item.path);
      return;
    }

    if (item.isDirectory) {
      if (_scrollController.hasClients) {
        _scrollOffsets[widget.tab.path] = _scrollController.offset;
      }
      await c.openLocalPath(item.path);
      return;
    }

    c.recordHistory(item.path);

    if (item.extension == 'zlock') {
      if (context.mounted) {
        await FileDialogs.showEncryptDecryptDialog(context, c, item);
      }
      return;
    }

    final savedHandler = c.defaultAppForExt(item.extension);
    if (savedHandler != null) {
      await _executeHandler(context, item, savedHandler);
      return;
    }

    await _openWithChooser(context, item);
  }

  void _showFloatingToast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xDD1E2229),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final currentPath = widget.tab.path;
    final items = c.itemsForTab(widget.tab);
    final isLoading = c.isTabLoading(widget.tab);

    if (currentPath != _lastRenderedPath && !isLoading) {
      _lastRenderedPath = currentPath;
      _scheduleScrollRestore(currentPath);
    }

    return ThemeBackground(
      preset: c.themePreset,
      isBrowser: true,
      child: Stack(
        children: [
          Column(
            children: [
              _buildBreadcrumbBar(context, currentPath),
              Expanded(
                child: !c.hasPermission
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.folder_off_rounded,
                                size: 64, color: Colors.orange),
                            const SizedBox(height: 12),
                            const Text('يرجى منح إذن الوصول للملفات أولاً'),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => c.requestPermission(),
                              child: const Text('منح الإذن'),
                            ),
                          ],
                        ),
                      )
                    : c.needsSafPrompt(currentPath)
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.security_rounded,
                                          size: 56, color: Color(0xFF1B74E4)),
                                      const SizedBox(height: 12),
                                      const Text(
                                        'الوصول إلى مجلد Android/data',
                                        style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold),
                                      ),
                                      const SizedBox(height: 8),
                                      const Text(
                                        'يتطلب أندرويد منح صلاحية SAF مرة واحدة لعرض ملفات هذا المجلد. اضغط أدناه ثم اختر "استخدام هذا المجلد".',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(fontSize: 13),
                                      ),
                                      const SizedBox(height: 14),
                                      FilledButton.icon(
                                        onPressed: () =>
                                            c.requestSafForPath(currentPath),
                                        icon: const Icon(
                                            Icons.folder_open_rounded),
                                        label: const Text('منح الصلاحية الآن'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        : isLoading && items.isEmpty
                        ? const Center(child: CircularProgressIndicator())
                        : items.isEmpty
                            ? RefreshIndicator(
                                onRefresh: () => c.loadDirectoryForTab(widget.tab),
                                child: ListView(
                                  children: const [
                                    SizedBox(height: 140),
                                    Center(
                                      child: Column(
                                        children: [
                                          Icon(Icons.folder_open_rounded,
                                              size: 64, color: Colors.grey),
                                          SizedBox(height: 10),
                                          Text('المجلد فارغ',
                                              style:
                                                  TextStyle(color: Colors.grey)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: () => c.loadDirectoryForTab(widget.tab),
                                child: TweenAnimationBuilder<double>(
                                  key: ValueKey('${currentPath}_${c.openAnimToken}'),
                                  tween: Tween(begin: 0.0, end: 1.0),
                                  duration: const Duration(milliseconds: 185),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, val, child) {
                                    return Opacity(
                                      opacity: val.clamp(0.0, 1.0),
                                      child: Transform.scale(
                                        scale: 0.955 + (0.045 * val),
                                        alignment: Alignment.topCenter,
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: _buildFilesView(context, items),
                                ),
                              ),
              ),
              if (c.hasClipboard && !c.isSelectionMode) _buildEsPasteBar(context),
              if (c.isSelectionMode && !_isDragging)
                _buildSelectionActionBar(context, items),
            ],
          ),

          // ES-style Floating Clipboard Indicator Bubble (frames 00:11-00:12)
          if (c.hasClipboard && !c.isSelectionMode)
            Positioned(
              left: 12,
              bottom: 74,
              child: Material(
                elevation: 4,
                shape: const CircleBorder(),
                color: Colors.grey.shade700.withValues(alpha: 0.85),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () {
                    _showFloatingToast(
                      context,
                      'في الحافظة: ${c.clipboardPaths.length} عنصر (${c.clipboardOp == ClipboardOperation.cut ? "قص" : "نسخ"})',
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(11),
                    child: Badge(
                      label: Text('${c.clipboardPaths.length}'),
                      child: const Icon(Icons.assignment_rounded,
                          color: Colors.white, size: 22),
                    ),
                  ),
                ),
              ),
            ),

          // ES-style Corner Drop Zones when dragging an item (frames 00:19-00:21)
          if (_isDragging) ...[
            // Bottom-left: Share Drop Zone
            Positioned(
              left: 0,
              bottom: 0,
              child: DragTarget<List<String>>(
                onAcceptWithDetails: (details) async {
                  setState(() => _isDragging = false);
                  await NativeChannel.shareFiles(details.data);
                  c.clearSelection();
                },
                builder: (context, candidate, _) {
                  final active = candidate.isNotEmpty;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: active ? 92 : 76,
                    height: active ? 92 : 76,
                    decoration: BoxDecoration(
                      color: active
                          ? Theme.of(context).colorScheme.primary
                          : Colors.black54,
                      borderRadius: const BorderRadius.only(
                        topRight: Radius.circular(64),
                      ),
                    ),
                    alignment: const Alignment(-0.35, 0.35),
                    child: const Icon(Icons.send_rounded,
                        color: Colors.white, size: 26),
                  );
                },
              ),
            ),
            // Bottom-right: Delete Drop Zone
            Positioned(
              right: 0,
              bottom: 0,
              child: DragTarget<List<String>>(
                onAcceptWithDetails: (details) {
                  setState(() => _isDragging = false);
                  FileDialogs.showDeleteConfirmDialog(
                      context, c, details.data);
                },
                builder: (context, candidate, _) {
                  final active = candidate.isNotEmpty;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: active ? 92 : 76,
                    height: active ? 92 : 76,
                    decoration: BoxDecoration(
                      color: active ? Colors.redAccent : Colors.black54,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(64),
                      ),
                    ),
                    alignment: const Alignment(0.35, 0.35),
                    child: const Icon(Icons.delete_rounded,
                        color: Colors.white, size: 26),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBreadcrumbBar(BuildContext context, String currentPath) {
    final storage = c.storageInfo;
    final pctInt = storage.usedPercentInt;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final segments = currentPath.split('/').where((s) => s.isNotEmpty).toList();

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171C24) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white10 : Colors.grey.shade200,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: segments.length,
                separatorBuilder: (_, __) => const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 2),
                    child: Icon(Icons.chevron_right_rounded,
                        size: 16, color: Colors.grey),
                  ),
                ),
                itemBuilder: (context, idx) {
                  final segPath = '/${segments.sublist(0, idx + 1).join('/')}';
                  final isLast = idx == segments.length - 1;
                  return InkWell(
                    onTap: () {
                      if (segPath.length >= c.rootPath.length) {
                        c.openLocalPath(segPath);
                      } else {
                        c.openLocalPath(c.rootPath);
                      }
                    },
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          segments[idx],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                isLast ? FontWeight.bold : FontWeight.normal,
                            color: isLast
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (pctInt >= 85 ? Colors.deepOrange : Colors.blue)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$pctInt%',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: pctInt >= 85 ? Colors.deepOrange : Colors.blue,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilesView(BuildContext context, List<FileItem> items) {
    switch (c.viewMode) {
      case ViewMode.largeIcons:
        return _buildGrid(context, items,
            crossAxisCount: 3, iconSize: 82, fontSize: 12.8);
      case ViewMode.mediumIcons:
        return _buildGrid(context, items,
            crossAxisCount: 4, iconSize: 68, fontSize: 11.8);
      case ViewMode.smallIcons:
        return _buildGrid(context, items,
            crossAxisCount: 5, iconSize: 52, fontSize: 10.5);
      case ViewMode.largeList:
        return _buildList(context, items,
            iconSize: 56, showDetails: false, dense: false);
      case ViewMode.mediumList:
        return _buildList(context, items,
            iconSize: 46, showDetails: false, dense: true);
      case ViewMode.smallList:
        return _buildList(context, items,
            iconSize: 36, showDetails: false, dense: true);
      case ViewMode.largeDetails:
        return _buildList(context, items,
            iconSize: 54, showDetails: true, dense: false);
      case ViewMode.mediumDetails:
        return _buildList(context, items,
            iconSize: 44, showDetails: true, dense: true);
      case ViewMode.smallDetails:
        return _buildList(context, items,
            iconSize: 34, showDetails: true, dense: true);
    }
  }

  Widget _buildGrid(
    BuildContext context,
    List<FileItem> items, {
    required int crossAxisCount,
    required double iconSize,
    required double fontSize,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    final folderColor = AppTheme.metaOf(c.themePreset).folderColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSeasonal = c.themePreset != AppThemePreset.esClassic;
    final nameColor = isDark ? Colors.white : const Color(0xFF0A0A0A);

    final scaledFont = MediaQuery.textScalerOf(context).scale(fontSize);
    final labelHeight = (scaledFont * 3.10).ceilToDouble() + 4.0;
    final mainExtent = 6.0 + iconSize + 5.0 + labelHeight + 5.0;

    return GridView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 28),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 6,
        crossAxisSpacing: 4,
        mainAxisExtent: mainExtent,
      ),
      itemCount: items.length,
      itemBuilder: (context, idx) {
        final item = items[idx];
        final selected = c.selectedPaths.contains(item.path);
        final pinned = c.isPinned(item.path);
        final dragPayload = c.isSelectionMode && selected
            ? c.selectedPaths.toList()
            : [item.path];

        final tileBg = selected
            ? primary.withValues(alpha: 0.22)
            : isSeasonal
                ? (isDark
                    ? const Color(0xFF0E1729).withValues(alpha: 0.74)
                    : Colors.white.withValues(alpha: 0.78))
                : null;

        final displayName = FormatUtils.toEnglishDigits(item.name);
        final nameDir = FormatUtils.hasArabic(displayName)
            ? TextDirection.rtl
            : TextDirection.ltr;

        Widget tileContent = Container(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 5),
          decoration: BoxDecoration(
            color: tileBg,
            borderRadius: BorderRadius.circular(11),
            border: selected
                ? Border.all(color: primary, width: 1.5)
                : isSeasonal
                    ? Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : Colors.white.withValues(alpha: 0.90),
                        width: 0.8,
                      )
                    : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  FileIconWidget(
                    item: item,
                    size: iconSize,
                    folderColor: folderColor,
                  ),
                  if (pinned && !c.isSelectionMode)
                    Positioned(
                      top: -2,
                      right: -2,
                      child: Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          color: primary,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.push_pin_rounded,
                            size: 11, color: Colors.white),
                      ),
                    ),
                  if (c.isSelectionMode)
                    Positioned(
                      bottom: -2,
                      left: -2,
                      child: Container(
                        width: 21,
                        height: 21,
                        decoration: BoxDecoration(
                          color: selected ? primary : Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? primary : Colors.grey.shade500,
                            width: 1.6,
                          ),
                        ),
                        child: selected
                            ? const Icon(Icons.check,
                                size: 14, color: Colors.white)
                            : null,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                displayName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textDirection: nameDir,
                textAlign: TextAlign.center,
                strutStyle: StrutStyle(
                  fontSize: fontSize,
                  height: 1.26,
                  forceStrutHeight: true,
                ),
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w700,
                  color: nameColor,
                  height: 1.26,
                ),
              ),
            ],
          ),
        );

        Widget interactive = GestureDetector(
          onTap: () => _onItemTap(context, item),
          child: c.isSelectionMode
              ? Draggable<List<String>>(
                  data: dragPayload,
                  onDragStarted: () => setState(() => _isDragging = true),
                  onDragEnd: (_) => setState(() => _isDragging = false),
                  onDraggableCanceled: (_, __) =>
                      setState(() => _isDragging = false),
                  feedback: Material(
                    color: Colors.transparent,
                    child: Opacity(
                      opacity: 0.85,
                      child: SizedBox(
                        width: 82,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FileIconWidget(item: item, size: iconSize),
                            Text(
                              dragPayload.length > 1
                                  ? '${dragPayload.length} عناصر'
                                  : item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: nameColor),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  childWhenDragging: Opacity(opacity: 0.35, child: tileContent),
                  child: tileContent,
                )
              : InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _onItemTap(context, item),
                  onLongPress: () => c.toggleSelect(item.path),
                  child: tileContent,
                ),
        );

        if (idx < 18 && !c.isSelectionMode) {
          interactive = TweenAnimationBuilder<double>(
            key: ValueKey('g_${item.path}_${c.openAnimToken}'),
            tween: Tween(begin: 0.0, end: 1.0),
            duration: Duration(milliseconds: 140 + (idx * 10)),
            curve: Curves.easeOutCubic,
            builder: (context, val, child) {
              return Opacity(
                opacity: val.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.91 + (0.09 * val),
                  child: child,
                ),
              );
            },
            child: interactive,
          );
        }

        // Allow dropping items onto folders to move them right inside!
        if (item.isDirectory) {
          return DragTarget<List<String>>(
            onWillAcceptWithDetails: (details) =>
                !details.data.contains(item.path),
            onAcceptWithDetails: (details) async {
              setState(() => _isDragging = false);
              await c.moveItemsToFolder(details.data, item.path);
              if (context.mounted) {
                _showFloatingToast(context, 'تم النقل إلى "${item.name}" بنجاح');
              }
            },
            builder: (context, candidate, _) {
              final hovering = candidate.isNotEmpty;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                decoration: hovering
                    ? BoxDecoration(
                        color: primary.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: primary, width: 1.8),
                      )
                    : null,
                child: interactive,
              );
            },
          );
        }

        return interactive;
      },
    );
  }

  Widget _buildList(
    BuildContext context,
    List<FileItem> items, {
    required double iconSize,
    required bool showDetails,
    required bool dense,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    final folderColor = AppTheme.metaOf(c.themePreset).folderColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nameColor = isDark ? Colors.white : const Color(0xFF0A0A0A);

    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.only(bottom: 28),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, idx) {
        final item = items[idx];
        final selected = c.selectedPaths.contains(item.path);
        final displayName = FormatUtils.toEnglishDigits(item.name);
        final nameDir = FormatUtils.hasArabic(displayName)
            ? TextDirection.rtl
            : TextDirection.ltr;
        Widget row = ListTile(
          dense: dense,
          selected: selected,
          selectedTileColor: primary.withValues(alpha: 0.16),
          leading: FileIconWidget(
            item: item,
            size: iconSize,
            folderColor: folderColor,
          ),
          title: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: nameDir,
              style: TextStyle(
                fontSize: dense ? 14.5 : 16,
                fontWeight: FontWeight.w700,
                color: nameColor,
              ),
            ),
          ),
          subtitle: showDetails
              ? Text(
                  item.isDirectory
                      ? FormatUtils.formatDate(item.modified)
                      : '${FormatUtils.formatSize(item.size)}  •  ${FormatUtils.formatDate(item.modified)}',
                  style: const TextStyle(fontSize: 11.5),
                )
              : null,
          trailing: c.isSelectionMode
              ? Checkbox(
                  value: selected,
                  onChanged: (_) => c.toggleSelect(item.path),
                )
              : null,
          onTap: () => _onItemTap(context, item),
          onLongPress: () => c.toggleSelect(item.path),
        );

        if (idx < 15 && !c.isSelectionMode) {
          row = TweenAnimationBuilder<double>(
            key: ValueKey('l_${item.path}_${c.openAnimToken}'),
            tween: Tween(begin: 0.0, end: 1.0),
            duration: Duration(milliseconds: 135 + (idx * 9)),
            curve: Curves.easeOutCubic,
            builder: (context, val, child) {
              return Opacity(
                opacity: val.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, (1.0 - val) * 10),
                  child: child,
                ),
              );
            },
            child: row,
          );
        }
        return row;
      },
    );
  }

  // Exact ES-style 3-button Paste Bar (لصق | + جديد | إلغاء) from frames 00:08-00:12
  Widget _buildEsPasteBar(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      elevation: 8,
      color: isDark ? const Color(0xFF1A212E) : Colors.white,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                  color: isDark ? Colors.white12 : Colors.grey.shade200),
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _actionBtn(Icons.content_paste_rounded, 'لصق', () async {
                final msg = await c.pasteHere();
                if (msg != null && context.mounted) {
                  _showFloatingToast(context, msg);
                }
              }, color: Theme.of(context).colorScheme.primary),
              _actionBtn(Icons.add_rounded, 'جديد', () {
                FileDialogs.showNewItemDialog(context, c);
              }),
              _actionBtn(Icons.undo_rounded, 'إلغاء', () {
                c.clearClipboard();
              }),
            ],
          ),
        ),
      ),
    );
  }

  // Exact ES-style 5-button Selection Action Bar (نسخ | قص | مسح | إعادة تسمية | أكثر)
  Widget _buildSelectionActionBar(BuildContext context, List<FileItem> items) {
    final selectedList = c.selectedPaths.toList();
    final singleItem = selectedList.length == 1
        ? items.where((e) => e.path == selectedList.first).firstOrNull
        : null;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      elevation: 8,
      color: isDark ? const Color(0xFF1A212E) : Colors.white,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                  color: isDark ? Colors.white12 : Colors.grey.shade200),
            ),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _actionBtn(Icons.content_copy_rounded, 'نسخ', () {
                c.copySelected();
              }),
              _actionBtn(Icons.content_cut_rounded, 'قص', () {
                c.cutSelected();
              }),
              _actionBtn(Icons.delete_outline_rounded, 'مسح', () {
                FileDialogs.showDeleteConfirmDialog(context, c, selectedList);
              }, color: Colors.redAccent),
              _actionBtn(
                Icons.drive_file_rename_outline_rounded,
                selectedList.length > 1 ? 'تسمية جماعية' : 'إعادة تسمية',
                () {
                  if (singleItem != null) {
                    FileDialogs.showRenameDialog(context, singleItem, () {
                      c.clearSelection();
                      c.refreshAllLocalTabs();
                    });
                  } else {
                    FileDialogs.showBatchRenameDialog(
                        context, c, selectedList);
                  }
                },
              ),
              PopupMenuButton<String>(
                icon: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.more_vert_rounded, size: 22),
                    SizedBox(height: 2),
                    Text('أكثر', style: TextStyle(fontSize: 10.5)),
                  ],
                ),
                onSelected: (val) async {
                  if (val == 'open_with' &&
                      singleItem != null &&
                      !singleItem.isDirectory) {
                    c.clearSelection();
                    await _openWithChooser(context, singleItem);
                  } else if (val == 'share') {
                    await NativeChannel.shareFiles(selectedList);
                    c.clearSelection();
                  } else if (val == 'copy_to') {
                    await FileDialogs.showCopyMoveToDialog(
                        context, c, selectedList,
                        isMove: false);
                  } else if (val == 'move_to') {
                    await FileDialogs.showCopyMoveToDialog(
                        context, c, selectedList,
                        isMove: true);
                  } else if (val == 'zip') {
                    await FileDialogs.showCompressDialog(
                        context, c, selectedList);
                  } else if (val == 'encrypt' &&
                      singleItem != null &&
                      !singleItem.isDirectory) {
                    await FileDialogs.showEncryptDecryptDialog(
                        context, c, singleItem);
                  } else if (val == 'pin' && singleItem != null) {
                    await c.togglePin(singleItem.path);
                    c.clearSelection();
                    if (context.mounted) {
                      _showFloatingToast(
                        context,
                        c.isPinned(singleItem.path)
                            ? 'تم التثبيت في المقدمة'
                            : 'تم إلغاء التثبيت',
                      );
                    }
                  } else if (val == 'props' && singleItem != null) {
                    if (singleItem.isApk) {
                      await FileDialogs.showApkDetailsDialog(
                          context, singleItem);
                    } else {
                      await FileDialogs.showPropertiesDialog(
                          context, singleItem);
                    }
                  } else if (val == 'associate_app' &&
                      singleItem != null &&
                      singleItem.isDirectory) {
                    c.clearSelection();
                    await _showAssociateAppDialog(context, singleItem);
                  } else if (val == 'fav' &&
                      singleItem != null &&
                      singleItem.isDirectory) {
                    c.toggleFavorite(singleItem.path);
                    c.clearSelection();
                    if (context.mounted) {
                      _showFloatingToast(
                        context,
                        c.isFavorite(singleItem.path)
                            ? 'تمت الإضافة للمفضلة'
                            : 'تمت الإزالة من المفضلة',
                      );
                    }
                  }
                },
                itemBuilder: (_) => [
                  if (singleItem != null && !singleItem.isDirectory)
                    const PopupMenuItem(
                      value: 'open_with',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.open_in_new_rounded, size: 20),
                        title: Text('فتح بواسطة...'),
                      ),
                    ),
                  if (singleItem != null && singleItem.isDirectory)
                    const PopupMenuItem(
                      value: 'associate_app',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.apps_rounded, size: 20),
                        title: Text('ربط بتطبيق'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'share',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.share_rounded, size: 20),
                      title: Text('مشاركة'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'move_to',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.drive_file_move_rounded, size: 20),
                      title: Text('نقل إلى...'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'copy_to',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.file_copy_rounded, size: 20),
                      title: Text('نسخ إلى...'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'zip',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.folder_zip_rounded, size: 20),
                      title: Text('ضغط إلى ZIP'),
                    ),
                  ),
                  if (singleItem != null && !singleItem.isDirectory)
                    PopupMenuItem(
                      value: 'encrypt',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          singleItem.extension == 'zlock'
                              ? Icons.lock_open_rounded
                              : Icons.lock_rounded,
                          size: 20,
                        ),
                        title: Text(singleItem.extension == 'zlock'
                            ? 'فك التشفير'
                            : 'تشفير بكلمة مرور'),
                      ),
                    ),
                  if (singleItem != null)
                    PopupMenuItem(
                      value: 'pin',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.push_pin_rounded, size: 20),
                        title: Text(c.isPinned(singleItem.path)
                            ? 'إلغاء التثبيت من المقدمة'
                            : 'تثبيت في المقدمة'),
                      ),
                    ),
                  if (singleItem != null)
                    const PopupMenuItem(
                      value: 'props',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.info_outline_rounded, size: 20),
                        title: Text('خصائص والبصمة الرقمية'),
                      ),
                    ),
                  if (singleItem != null && singleItem.isDirectory)
                    PopupMenuItem(
                      value: 'fav',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.star_rounded, size: 20),
                        title: Text(
                          c.isFavorite(singleItem.path)
                              ? 'إزالة من المفضلة'
                              : 'إضافة للمفضلة',
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showAssociateAppDialog(
    BuildContext context,
    FileItem folder,
  ) async {
    String? selectedPkg = c.getFolderAssociatedApp(folder.path);
    String searchQuery = '';
    bool showSystem = false;
    List<InstalledAppInfo>? allApps = NativeChannel.cachedInstalledApps;
    bool loading = allApps == null;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            if (loading) {
              NativeChannel.getInstalledApps().then((loaded) {
                if (ctx.mounted && loading) {
                  setDlgState(() {
                    allApps = loaded;
                    loading = false;
                  });
                }
              });
            }

            final q = searchQuery.trim().toLowerCase();
            final visibleApps = (allApps ?? const <InstalledAppInfo>[])
                .where((a) => showSystem || !a.isSystemApp)
                .where((a) =>
                    q.isEmpty ||
                    a.name.toLowerCase().contains(q) ||
                    a.packageName.toLowerCase().contains(q))
                .toList();

            final primary = Theme.of(ctx).colorScheme.primary;

            return AlertDialog(
              titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              contentPadding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ربط بتطبيق',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    FormatUtils.toEnglishDigits(folder.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                height: MediaQuery.of(ctx).size.height * 0.56,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              decoration: const InputDecoration(
                                isDense: true,
                                prefixIcon:
                                    Icon(Icons.search_rounded, size: 19),
                                hintText: 'ابحث عن تطبيق...',
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                              ),
                              onChanged: (v) =>
                                  setDlgState(() => searchQuery = v),
                            ),
                          ),
                          const SizedBox(width: 6),
                          FilterChip(
                            label: const Text('النظام',
                                style: TextStyle(fontSize: 11.5)),
                            selected: showSystem,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) =>
                                setDlgState(() => showSystem = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    Expanded(
                      child: loading
                          ? const Center(child: CircularProgressIndicator())
                          : ListView.separated(
                              itemCount: 1 + visibleApps.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, idx) {
                                if (idx == 0) {
                                  final noneSelected = selectedPkg == null;
                                  return ListTile(
                                    dense: true,
                                    selected: noneSelected,
                                    leading: Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: Colors.grey
                                            .withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(Icons.block_rounded,
                                          color: Colors.grey, size: 20),
                                    ),
                                    title: const Text(
                                      'بلا',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: const Text(
                                      'إزالة ربط التطبيق عن هذا المجلد',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                    trailing: Icon(
                                      noneSelected
                                          ? Icons.radio_button_checked_rounded
                                          : Icons.radio_button_off_rounded,
                                      color: noneSelected
                                          ? primary
                                          : Colors.grey,
                                    ),
                                    onTap: () =>
                                        setDlgState(() => selectedPkg = null),
                                  );
                                }

                                final app = visibleApps[idx - 1];
                                final isSel = selectedPkg == app.packageName;
                                return ListTile(
                                  dense: true,
                                  selected: isSel,
                                  leading: LazyAppIcon(
                                    packageName: app.packageName,
                                    size: 38,
                                  ),
                                  title: Text(
                                    FormatUtils.toEnglishDigits(app.name),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    app.packageName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  trailing: Icon(
                                    isSel
                                        ? Icons.radio_button_checked_rounded
                                        : Icons.radio_button_off_rounded,
                                    color: isSel ? primary : Colors.grey,
                                  ),
                                  onTap: () => setDlgState(
                                      () => selectedPkg = app.packageName),
                                );
                              },
                            ),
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
                    await c.setFolderAssociatedApp(folder.path, selectedPkg);
                    if (context.mounted) {
                      _showFloatingToast(
                        context,
                        selectedPkg == null
                            ? 'تم إلغاء ربط التطبيق عن المجلد'
                            : 'تم ربط المجلد بالتطبيق بنجاح',
                      );
                    }
                  },
                  child: const Text('موافق'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _actionBtn(
    IconData icon,
    String label,
    VoidCallback? onTap, {
    Color? color,
  }) {
    final disabled = onTap == null;
    final effectiveColor = disabled ? Colors.grey.shade400 : color;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: effectiveColor),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(fontSize: 10.5, color: effectiveColor)),
          ],
        ),
      ),
    );
  }
}
