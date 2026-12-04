import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/native_channel.dart';
import '../state/file_manager_controller.dart';
import '../widgets/es_drawer.dart';
import '../widgets/file_dialogs.dart';
import '../widgets/view_sort_dialog.dart';
import 'category_screen.dart';
import 'file_browser_screen.dart';
import 'home_dashboard.dart';
import 'recycle_bin_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'storage_analyzer_screen.dart';
import 'text_editor_screen.dart';

class MainShell extends StatefulWidget {
  final FileManagerController controller;

  const MainShell({super.key, required this.controller});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  late PageController _pageController;
  int _lastProgrammaticNonce = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastProgrammaticNonce = widget.controller.programmaticTabNonce;
    _pageController = PageController(initialPage: widget.controller.activeTabIndex);
    widget.controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    final c = widget.controller;
    if (c.programmaticTabNonce != _lastProgrammaticNonce) {
      _lastProgrammaticNonce = c.programmaticTabNonce;
      if (_pageController.hasClients) {
        final target = c.activeTabIndex.clamp(0, c.tabs.length - 1);
        _pageController.jumpToPage(target);
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.refreshPermissionAndStorage();
    }
  }

  void _openCategory(FileCategory category) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryScreen(
          controller: widget.controller,
          category: category,
        ),
      ),
    );
  }

  void _openAnalyzer() {
    final active = widget.controller.activeTab;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StorageAnalyzerScreen(
          controller: widget.controller,
          initialPath: active.kind == TabKind.local ? active.path : null,
          onOpenFolder: (path) => widget.controller.openLocalPath(path),
        ),
      ),
    );
  }

  void _openRecycleBin() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RecycleBinScreen(rootPath: widget.controller.rootPath),
      ),
    ).then((_) => widget.controller.refreshAllLocalTabs());
  }

  void _openTextEditor() {
    final defaultDir = widget.controller.activeTab.kind == TabKind.local
        ? widget.controller.activeTab.path
        : widget.controller.rootPath;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TextEditorScreen(defaultDirectory: defaultDir),
      ),
    ).then((_) => widget.controller.refreshAllLocalTabs());
  }

  void _openWifiServer() {
    FileDialogs.showWifiServerDialog(context, widget.controller);
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsScreen(controller: widget.controller),
      ),
    );
  }

  void _openSearch() {
    final searchRoot = widget.controller.activeTab.kind == TabKind.local
        ? widget.controller.activeTab.path
        : widget.controller.rootPath;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SearchScreen(
          controller: widget.controller,
          searchRoot: searchRoot,
        ),
      ),
    );
  }

  void _openHistorySheet() {
    final history = widget.controller.existingHistory;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SizedBox(
        height: 420,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('السجل (المحفوظات)',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  if (history.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        widget.controller.clearHistory();
                        Navigator.pop(ctx);
                      },
                      child: const Text('مسح السجل'),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: history.isEmpty
                  ? const Center(
                      child: Text('لا توجد ملفات في السجل بعد',
                          style: TextStyle(color: Colors.grey)))
                  : ListView.separated(
                      itemCount: history.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final path = history[idx];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.history_rounded),
                          title: Text(p.basename(path),
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(path,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11)),
                          onTap: () {
                            Navigator.pop(ctx);
                            NativeChannel.openFile(path);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _openWindowsSheet() {
    final c = widget.controller;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: c,
        builder: (_, __) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('النوافذ والتبويبات المفتوحة',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      c.openLocalPath(c.rootPath, newTab: true);
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('تبويب جديد'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...List.generate(c.tabs.length, (i) {
                final tab = c.tabs[i];
                final active = i == c.activeTabIndex;
                return Card(
                  color: active
                      ? Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.12)
                      : null,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(
                      tab.kind == TabKind.home
                          ? Icons.home_rounded
                          : Icons.smartphone_rounded,
                      color: active
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(tab.title),
                    subtitle: tab.path.isNotEmpty
                        ? Text(tab.path,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11))
                        : null,
                    trailing: c.tabs.length > 1
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () => c.closeTab(i),
                          )
                        : null,
                    onTap: () {
                      Navigator.pop(ctx);
                      c.switchTab(i);
                    },
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final canPop = !c.isSelectionMode && c.activeTab.kind == TabKind.home;
        return PopScope(
          canPop: canPop,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              c.handleBackPress();
            }
          },
          child: Scaffold(
            key: _scaffoldKey,
            drawerEdgeDragWidth: 18,
            drawer: EsDrawer(
              controller: c,
              onOpenCategory: _openCategory,
              onOpenAnalyzer: _openAnalyzer,
              onOpenRecycleBin: _openRecycleBin,
              onOpenTextEditor: _openTextEditor,
              onOpenWifiServer: _openWifiServer,
              onOpenSettings: _openSettings,
            ),
            appBar: c.isSelectionMode
                ? _buildSelectionAppBar(c)
                : _buildEsAppBar(c),
            body: Stack(
              children: [
                Column(
                  children: [
                    if (c.activeOp != null && c.opMinimized)
                      _buildMiniProgressBar(context, c),
                    Expanded(
                      child: c.isDualPane
                          ? _buildDualPaneBody(context, c)
                          : PageView.builder(
                              controller: _pageController,
                              physics: const BouncingScrollPhysics(
                                parent: PageScrollPhysics(),
                              ),
                              itemCount: c.tabs.length,
                              onPageChanged: (idx) {
                                c.setActiveTabFromSwipe(idx);
                              },
                              itemBuilder: (context, idx) {
                                final tab = c.tabs[idx];
                                if (tab.kind == TabKind.home) {
                                  return HomeDashboard(
                                    key: ValueKey(tab.id),
                                    controller: c,
                                    onOpenCategory: _openCategory,
                                    onOpenAnalyzer: _openAnalyzer,
                                    onOpenRecycleBin: _openRecycleBin,
                                    onOpenTextEditor: _openTextEditor,
                                    onOpenWifiServer: _openWifiServer,
                                    onOpenSettings: _openSettings,
                                    onOpenHistory: _openHistorySheet,
                                  );
                                }
                                return FileBrowserScreen(
                                  key: ValueKey(tab.id),
                                  controller: c,
                                  tab: tab,
                                );
                              },
                            ),
                    ),
                  ],
                ),
                if (c.activeOp != null && !c.opMinimized)
                  _buildProgressOverlay(context, c),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDualPaneBody(BuildContext context, FileManagerController c) {
    final localIndices = <int>[];
    for (int i = 0; i < c.tabs.length; i++) {
      if (c.tabs[i].kind == TabKind.local) localIndices.add(i);
    }
    if (localIndices.length < 2) {
      return FileBrowserScreen(controller: c, tab: c.activeTab);
    }
    final idx1 = localIndices[0];
    final idx2 = localIndices[1];
    final tab1 = c.tabs[idx1];
    final tab2 = c.tabs[idx2];
    final primary = Theme.of(context).colorScheme.primary;

    Widget pane(int tabIdx, TabItem tab, String badge) {
      final isFocused = c.activeTabIndex == tabIdx;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapDown: (_) {
            if (c.activeTabIndex != tabIdx) {
              c.switchTab(tabIdx);
            }
          },
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(
                color: isFocused ? primary : Colors.grey.withValues(alpha: 0.25),
                width: isFocused ? 2.0 : 0.8,
              ),
            ),
            child: FileBrowserScreen(
              key: ValueKey('dual_${tab.id}'),
              controller: c,
              tab: tab,
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        pane(idx1, tab1, 'محلي 1'),
        Container(
          height: 6,
          color: primary.withValues(alpha: 0.25),
        ),
        pane(idx2, tab2, 'محلي 2'),
      ],
    );
  }

  Widget _buildMiniProgressBar(BuildContext context, FileManagerController c) {
    final op = c.activeOp!;
    final opColor = op.op == 'delete'
        ? const Color(0xFFE53935)
        : op.op == 'move'
            ? const Color(0xFF00897B)
            : Theme.of(context).colorScheme.primary;
    final opIcon = op.op == 'delete'
        ? Icons.delete_sweep_rounded
        : op.op == 'move'
            ? Icons.drive_file_move_rounded
            : Icons.file_copy_rounded;

    return Material(
      color: opColor.withValues(alpha: 0.14),
      child: InkWell(
        onTap: () => c.expandActiveOp(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(opIcon, size: 18, color: opColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${op.title}: ${op.currentFile}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (op.speedBps > 0 && op.op != 'delete') ...[
                    Text(
                      '${FormatUtils.formatSize(op.speedBps)}/s  •  ',
                      style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                    ),
                  ],
                  Text(
                    '${op.percent}%',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: opColor),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: op.percent / 100.0,
                  color: opColor,
                  minHeight: 4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressOverlay(BuildContext context, FileManagerController c) {
    final op = c.activeOp!;
    final opColor = op.op == 'delete'
        ? const Color(0xFFE53935)
        : op.op == 'move'
            ? const Color(0xFF00897B)
            : Theme.of(context).colorScheme.primary;
    final opIcon = op.op == 'delete'
        ? Icons.delete_sweep_rounded
        : op.op == 'move'
            ? Icons.drive_file_move_rounded
            : Icons.file_copy_rounded;

    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Card(
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: opColor.withValues(alpha: 0.14),
                    child: Icon(opIcon, color: opColor, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      op.title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  Text(
                    '${op.percent}%',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: opColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: op.percent / 100.0,
                  color: opColor,
                  minHeight: 8,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                op.currentFile,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: FormatUtils.hasArabic(op.currentFile)
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'العناصر: ${op.doneItems} / ${op.totalItems}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  if (op.totalBytes > 0 && op.op != 'delete')
                    Text(
                      '${FormatUtils.formatSize(op.doneBytes)} / ${FormatUtils.formatSize(op.totalBytes)}${op.speedBps > 0 ? ' • ${FormatUtils.formatSize(op.speedBps)}/s' : ''}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => c.cancelActiveOp(),
                    child: const Text('إلغاء',
                        style: TextStyle(color: Colors.redAccent)),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () => c.minimizeActiveOp(),
                    child: const Text('إخفاء للخلفية'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildSelectionAppBar(FileManagerController c) {
    final total = c.currentItems.length;
    final count = c.selectedPaths.length;
    final allSelected = total > 0 && count == total;

    return AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 12,
      title: Text(
        '$count/$total',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            if (allSelected) {
              c.clearSelection();
            } else {
              c.selectAll();
            }
          },
          icon: Icon(
            allSelected ? Icons.deselect_rounded : Icons.check_box_outlined,
            color: Colors.white,
            size: 18,
          ),
          label: Text(
            allSelected ? 'إلغاء الكل' : 'تحديد الكل',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
        TextButton.icon(
          onPressed: count >= 2 ? () => c.selectRange() : null,
          icon: Icon(
            Icons.linear_scale_rounded,
            color: count >= 2 ? Colors.white : Colors.white54,
            size: 18,
          ),
          label: Text(
            'النطاق',
            style: TextStyle(
              color: count >= 2 ? Colors.white : Colors.white54,
              fontSize: 12,
            ),
          ),
        ),
        TextButton(
          onPressed: () => c.clearSelection(),
          child: const Text(
            'إلغاء',
            style: TextStyle(color: Colors.white, fontSize: 12.5),
          ),
        ),
      ],
    );
  }

  PreferredSizeWidget _buildEsAppBar(FileManagerController c) {
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.menu_rounded),
        onPressed: () => _scaffoldKey.currentState?.openDrawer(),
      ),
      titleSpacing: 0,
      title: SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: c.tabs.length + 1,
          separatorBuilder: (_, __) => const SizedBox(width: 5),
          itemBuilder: (context, idx) {
            // Last item: "+" button to add a new independent local file tab
            if (idx == c.tabs.length) {
              return InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => c.openLocalPath(c.rootPath, newTab: true),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.add_rounded,
                      size: 19, color: Colors.white),
                ),
              );
            }

            final tab = c.tabs[idx];
            final active = idx == c.activeTabIndex;
            return InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => c.switchTab(idx),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: EdgeInsets.symmetric(
                  horizontal: active ? 10 : 8,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? Colors.white.withValues(alpha: 0.26)
                      : Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(18),
                  border: active
                      ? Border.all(color: Colors.white.withValues(alpha: 0.45))
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      tab.kind == TabKind.home
                          ? Icons.home_rounded
                          : Icons.folder_rounded,
                      size: 16,
                      color: active ? Colors.white : Colors.white70,
                    ),
                    const SizedBox(width: 5),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: active ? 95 : 58),
                      child: Text(
                        tab.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: active ? Colors.white : Colors.white70,
                          fontSize: active ? 12.5 : 11.5,
                          fontWeight:
                              active ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                    if (active && c.tabs.length > 1 && tab.kind != TabKind.home) ...[
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: () => c.closeTab(idx),
                        child: const Icon(Icons.close_rounded,
                            size: 15, color: Colors.white70),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        IconButton(
          icon: Icon(
            c.isDualPane
                ? Icons.splitscreen_rounded
                : Icons.view_agenda_outlined,
          ),
          tooltip: 'الوضع المزدوج (محلي 1 + محلي 2)',
          onPressed: () => c.toggleDualPane(),
        ),
        IconButton(
          icon: const Icon(Icons.search_rounded),
          tooltip: 'بحث',
          onPressed: _openSearch,
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (val) {
            switch (val) {
              case 'new':
                if (c.activeTab.kind != TabKind.local) {
                  c.openLocalPath(c.rootPath).then((_) {
                    if (mounted) FileDialogs.showNewItemDialog(context, c);
                  });
                } else {
                  FileDialogs.showNewItemDialog(context, c);
                }
                break;
              case 'refresh':
                c.refreshCurrentDir();
                break;
              case 'view':
                ViewSortDialog.show(context, c);
                break;
              case 'windows':
                _openWindowsSheet();
                break;
              case 'analyzer':
                _openAnalyzer();
                break;
              case 'history':
                _openHistorySheet();
                break;
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'new',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.add_rounded),
                title: Text('جديد'),
              ),
            ),
            PopupMenuItem(
              value: 'refresh',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.refresh_rounded),
                title: Text('تحديث'),
              ),
            ),
            PopupMenuItem(
              value: 'view',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.grid_view_rounded),
                title: Text('عرض'),
              ),
            ),
            PopupMenuItem(
              value: 'windows',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.tab_rounded),
                title: Text('نوافذ'),
              ),
            ),
            PopupMenuItem(
              value: 'analyzer',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.pie_chart_outline_rounded),
                title: Text('محلل الملف'),
              ),
            ),
            PopupMenuItem(
              value: 'history',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.history_rounded),
                title: Text('السجل'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
