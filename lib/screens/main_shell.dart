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
  int _lastSyncedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastSyncedIndex = widget.controller.activeTabIndex;
    _pageController = PageController(initialPage: _lastSyncedIndex);
    widget.controller.addListener(_syncPageWithController);
  }

  void _syncPageWithController() {
    final target = widget.controller.activeTabIndex;
    if (target != _lastSyncedIndex && _pageController.hasClients) {
      _lastSyncedIndex = target;
      _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncPageWithController);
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
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StorageAnalyzerScreen(
          controller: widget.controller,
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
    ).then((_) => widget.controller.refreshCurrentDir());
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
    ).then((_) => widget.controller.refreshCurrentDir());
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
                  const Text('النوافذ المفتوحة',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      c.openLocalPath(c.rootPath, newTab: true);
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('نافذة جديدة'),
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
            body: PageView.builder(
              controller: _pageController,
              itemCount: c.tabs.length,
              onPageChanged: (idx) {
                _lastSyncedIndex = idx;
                c.switchTab(idx);
              },
              itemBuilder: (context, idx) {
                final tab = c.tabs[idx];
                if (tab.kind == TabKind.home) {
                  return HomeDashboard(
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
                return FileBrowserScreen(controller: c, tab: tab);
              },
            ),
          ),
        );
      },
    );
  }

  // Exact ES-style Selection AppBar (frames 00:07 & 00:18: 1/239 | تحديد الكل | تحديد النطاق | إلغاء)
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
            allSelected
                ? Icons.deselect_rounded
                : Icons.check_box_outlined,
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
          itemCount: c.tabs.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (context, idx) {
            final tab = c.tabs[idx];
            final active = idx == c.activeTabIndex;
            if (active) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      tab.kind == TabKind.home
                          ? Icons.home_rounded
                          : Icons.smartphone_rounded,
                      size: 17,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 110),
                      child: Text(
                        tab.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (c.tabs.length > 1) ...[
                      const SizedBox(width: 4),
                      GestureDetector(
                        onTap: () => c.closeTab(idx),
                        child: const Icon(Icons.close_rounded,
                            size: 16, color: Colors.white70),
                      ),
                    ],
                  ],
                ),
              );
            }
            return InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => c.switchTab(idx),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  tab.kind == TabKind.home
                      ? Icons.home_outlined
                      : Icons.smartphone_outlined,
                  size: 20,
                  color: Colors.white70,
                ),
              ),
            );
          },
        ),
      ),
      actions: [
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
