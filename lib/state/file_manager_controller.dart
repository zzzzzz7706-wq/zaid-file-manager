import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/file_item.dart';
import '../services/analyzer_service.dart';
import '../services/file_service.dart';
import '../services/native_channel.dart';
import '../services/recycle_service.dart';
import '../services/wifi_server_service.dart';
import '../theme/app_theme.dart';

class FileOpProgress {
  final String op;
  final String currentFile;
  final int doneBytes;
  final int totalBytes;
  final int doneItems;
  final int totalItems;
  final int percent;
  final bool isDone;
  final bool cancelled;

  const FileOpProgress({
    required this.op,
    required this.currentFile,
    required this.doneBytes,
    required this.totalBytes,
    required this.doneItems,
    required this.totalItems,
    required this.percent,
    required this.isDone,
    required this.cancelled,
  });

  String get title {
    switch (op) {
      case 'move':
        return 'جاري نقل الملفات...';
      case 'delete':
        return 'جاري حذف الملفات...';
      default:
        return 'جاري نسخ الملفات...';
    }
  }
}

class FileManagerController extends ChangeNotifier {
  SharedPreferences? _prefs;
  final WifiServerService wifiServer = WifiServerService();
  StreamSubscription<Map<String, dynamic>>? _opSub;

  FileOpProgress? activeOp;
  bool opMinimized = false;

  bool hasPermission = false;
  StorageInfo storageInfo = StorageInfo.empty;

  // Settings
  ViewMode viewMode = ViewMode.mediumIcons;
  SortField sortField = SortField.name;
  bool sortAscending = true;
  bool showHiddenFiles = false;
  bool ignoreNomedia = false;
  bool useRecycleBin = true;
  AppThemePreset themePreset = AppThemePreset.esClassic;

  // 3 ready-to-swipe tabs: Home + Local 1 + Local 2 (extra independent file tab!)
  final List<TabItem> tabs = [
    TabItem(
      id: 'home',
      kind: TabKind.home,
      path: '',
      title: 'الصفحة الرئيسية',
    ),
    TabItem(
      id: 'local_1',
      kind: TabKind.local,
      path: '/storage/emulated/0',
      title: 'محلي 1',
    ),
    TabItem(
      id: 'local_2',
      kind: TabKind.local,
      path: '/storage/emulated/0',
      title: 'محلي 2',
    ),
  ];
  int activeTabIndex = 0;

  // Event counter for programmatic tab changes (so manual swipes never bounce!)
  int programmaticTabNonce = 0;

  // Per-tab directory cache so swiping between tabs is instant & flicker-free
  final Map<String, List<FileItem>> _tabItemsCache = {};
  final Set<String> _loadingTabIds = {};

  // Recent files preview for Home Dashboard
  List<FileItem> recentPreviewFiles = [];

  // Selection & clipboard (clipboard persists across all tabs!)
  final Set<String> selectedPaths = {};
  List<String> clipboardPaths = [];
  ClipboardOperation? clipboardOp;

  // Bookmarks, pinned items & history
  List<String> favorites = [];
  List<String> pinnedPaths = [];
  List<String> history = [];
  final Set<String> _safRequiredPaths = {};

  TabItem get activeTab => tabs[activeTabIndex];
  bool get isSelectionMode => selectedPaths.isNotEmpty;
  bool get hasClipboard => clipboardPaths.isNotEmpty && clipboardOp != null;
  String get rootPath => storageInfo.rootPath;

  bool needsSafPrompt(String path) => _safRequiredPaths.contains(path);

  List<FileItem> itemsForTab(TabItem tab) => _tabItemsCache[tab.id] ?? [];
  bool isTabLoading(TabItem tab) => _loadingTabIds.contains(tab.id);
  List<FileItem> get currentItems => itemsForTab(activeTab);
  bool get isLoadingDir => isTabLoading(activeTab);

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    viewMode = ViewMode.values[
        (_prefs!.getInt('viewMode') ?? ViewMode.mediumIcons.index)
            .clamp(0, ViewMode.values.length - 1)];
    sortField = SortField.values[
        (_prefs!.getInt('sortField') ?? SortField.name.index)
            .clamp(0, SortField.values.length - 1)];
    sortAscending = _prefs!.getBool('sortAscending') ?? true;
    showHiddenFiles = _prefs!.getBool('showHiddenFiles') ?? false;
    ignoreNomedia = _prefs!.getBool('ignoreNomedia') ?? false;
    useRecycleBin = _prefs!.getBool('useRecycleBin') ?? true;
    final presetIdx = _prefs!.getInt('themePreset') ?? 0;
    themePreset = AppThemePreset
        .values[presetIdx.clamp(0, AppThemePreset.values.length - 1)];
    favorites = _prefs!.getStringList('favorites') ?? [];
    pinnedPaths = _prefs!.getStringList('pinnedPaths') ?? [];
    history = _prefs!.getStringList('history') ?? [];

    _opSub = NativeChannel.operationProgressStream.listen((data) {
      final isDone = data['isDone'] as bool? ?? false;
      if (isDone) {
        activeOp = null;
        opMinimized = false;
        notifyListeners();
        refreshAllLocalTabs();
      } else {
        activeOp = FileOpProgress(
          op: data['op'] as String? ?? 'copy',
          currentFile: data['currentFile'] as String? ?? '',
          doneBytes: (data['doneBytes'] as num?)?.toInt() ?? 0,
          totalBytes: (data['totalBytes'] as num?)?.toInt() ?? 0,
          doneItems: (data['doneItems'] as num?)?.toInt() ?? 0,
          totalItems: (data['totalItems'] as num?)?.toInt() ?? 1,
          percent: (data['percent'] as num?)?.toInt() ?? 0,
          isDone: false,
          cancelled: data['cancelled'] as bool? ?? false,
        );
        notifyListeners();
      }
    });

    await refreshPermissionAndStorage();
  }

  void minimizeActiveOp() {
    opMinimized = true;
    notifyListeners();
  }

  void expandActiveOp() {
    opMinimized = false;
    notifyListeners();
  }

  Future<void> cancelActiveOp() async {
    await NativeChannel.cancelFileOperation();
  }

  String? defaultAppForExt(String ext) {
    if (ext.isEmpty) return null;
    return _prefs?.getString('default_app_${ext.toLowerCase()}');
  }

  Future<void> setDefaultAppForExt(String ext, String handlerKey) async {
    if (ext.isEmpty) return;
    await _prefs?.setString('default_app_${ext.toLowerCase()}', handlerKey);
  }

  Future<void> clearDefaultApps() async {
    final keys = _prefs?.getKeys().where((k) => k.startsWith('default_app_')).toList() ?? [];
    for (final k in keys) {
      await _prefs?.remove(k);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _opSub?.cancel();
    super.dispose();
  }

  Future<void> refreshPermissionAndStorage() async {
    hasPermission = await NativeChannel.hasStoragePermission();
    storageInfo = await NativeChannel.getStorageInfo();
    final root = storageInfo.rootPath;

    for (final tab in tabs) {
      if (tab.kind == TabKind.local && tab.path.isEmpty) {
        tab.path = root;
      }
    }

    if (favorites.isEmpty && root.isNotEmpty) {
      favorites = [
        p.join(root, 'Download'),
        p.join(root, 'DCIM'),
        p.join(root, 'Documents'),
        p.join(root, 'Pictures'),
      ];
    }
    notifyListeners();

    if (hasPermission) {
      for (final tab in tabs) {
        if (tab.kind == TabKind.local) {
          loadDirectoryForTab(tab);
        }
      }
      _loadRecentPreview();
    }
  }

  Future<void> _loadRecentPreview() async {
    try {
      final list = await AnalyzerService.scanCategory(
        rootPath,
        FileCategory.recent,
        ignoreNomedia: ignoreNomedia,
      );
      recentPreviewFiles = list.take(5).toList();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> requestPermission() async {
    await NativeChannel.requestStoragePermission();
  }

  String _titleForLocalTab(TabItem tab, String normalizedPath) {
    if (normalizedPath == rootPath) {
      final localTabs = tabs.where((t) => t.kind == TabKind.local).toList();
      final idx = localTabs.indexOf(tab);
      return idx >= 0 ? 'محلي ${idx + 1}' : 'محلي';
    }
    return p.basename(normalizedPath);
  }

  // --- Tabs ---
  void openHomeTab() {
    clearSelection();
    final idx = tabs.indexWhere((t) => t.kind == TabKind.home);
    if (idx != -1) {
      activeTabIndex = idx;
    } else {
      tabs.insert(
        0,
        TabItem(
          id: 'home',
          kind: TabKind.home,
          path: '',
          title: 'الصفحة الرئيسية',
        ),
      );
      activeTabIndex = 0;
    }
    programmaticTabNonce++;
    notifyListeners();
  }

  Future<void> openLocalPath(String dirPath, {bool newTab = false}) async {
    clearSelection();
    final normalized = dirPath.isEmpty ? rootPath : dirPath;

    // If currently on a local tab and not requesting a new tab, navigate INSIDE that exact tab!
    if (!newTab && activeTab.kind == TabKind.local) {
      activeTab.path = normalized;
      activeTab.title = _titleForLocalTab(activeTab, normalized);
      notifyListeners();
      await loadDirectoryForTab(activeTab);
      return;
    }

    // If on Home and not requesting newTab, jump to the first local tab
    if (!newTab) {
      final existingIdx = tabs.indexWhere((t) => t.kind == TabKind.local);
      if (existingIdx != -1) {
        activeTabIndex = existingIdx;
        final targetTab = tabs[existingIdx];
        targetTab.path = normalized;
        targetTab.title = _titleForLocalTab(targetTab, normalized);
        programmaticTabNonce++;
        notifyListeners();
        await loadDirectoryForTab(targetTab);
        return;
      }
    }

    // Create a brand new independent local tab
    final localCount = tabs.where((t) => t.kind == TabKind.local).length + 1;
    final tab = TabItem(
      id: 'tab_${DateTime.now().microsecondsSinceEpoch}',
      kind: TabKind.local,
      path: normalized,
      title: normalized == rootPath ? 'محلي $localCount' : p.basename(normalized),
    );
    tabs.add(tab);
    activeTabIndex = tabs.length - 1;
    programmaticTabNonce++;
    notifyListeners();
    await loadDirectoryForTab(tab);
  }

  // Called when user taps a tab pill or window item
  Future<void> switchTab(int index) async {
    if (index < 0 || index >= tabs.length) return;
    if (activeTabIndex == index) return;
    clearSelection();
    activeTabIndex = index;
    programmaticTabNonce++;
    notifyListeners();
    await _ensureActiveTabLoaded();
  }

  // Called when user SWIPES the PageView horizontally (never triggers animateToPage back!)
  Future<void> setActiveTabFromSwipe(int index) async {
    if (index < 0 || index >= tabs.length) return;
    if (activeTabIndex == index) return;
    clearSelection();
    activeTabIndex = index;
    notifyListeners();
    await _ensureActiveTabLoaded();
  }

  Future<void> _ensureActiveTabLoaded() async {
    final tab = activeTab;
    if (tab.kind == TabKind.local) {
      if (!_tabItemsCache.containsKey(tab.id)) {
        await loadDirectoryForTab(tab);
      }
    } else {
      storageInfo = await NativeChannel.getStorageInfo();
      notifyListeners();
    }
  }

  Future<void> closeTab(int index) async {
    if (tabs.length <= 1) {
      openHomeTab();
      return;
    }
    clearSelection();
    final removed = tabs.removeAt(index);
    _tabItemsCache.remove(removed.id);
    if (activeTabIndex >= tabs.length) {
      activeTabIndex = tabs.length - 1;
    }
    programmaticTabNonce++;
    notifyListeners();
    await _ensureActiveTabLoaded();
  }

  Future<bool> handleBackPress() async {
    if (isSelectionMode) {
      clearSelection();
      return false;
    }
    if (activeTab.kind == TabKind.local) {
      final cur = activeTab.path;
      if (cur != rootPath && cur.startsWith(rootPath)) {
        final parent = p.dirname(cur);
        await openLocalPath(parent);
        return false;
      }
      openHomeTab();
      return false;
    }
    return true;
  }

  // --- Directory Loading ---
  bool _isAndroidDataOrObbRoot(String path) {
    final norm = path.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    return norm.endsWith('/Android/data') || norm.endsWith('/Android/obb');
  }

  bool _isRestrictedAndroidPath(String path) {
    final norm = path.replaceAll('\\', '/');
    return norm.endsWith('/Android/data') ||
        norm.contains('/Android/data/') ||
        norm.endsWith('/Android/obb') ||
        norm.contains('/Android/obb/');
  }

  Future<void> loadDirectoryForTab(TabItem tab) async {
    if (tab.kind != TabKind.local) return;
    _loadingTabIds.add(tab.id);
    notifyListeners();
    var items = await FileService.listDirectory(
      tab.path,
      showHidden: showHiddenFiles,
      sortField: sortField,
      ascending: sortAscending,
    );

    if (items.isEmpty && _isAndroidDataOrObbRoot(tab.path)) {
      // Instantly enumerate installed app data folders via PackageManager + File.exists()!
      items = await NativeChannel.listAndroidDataFolders(tab.path);
      _safRequiredPaths.remove(tab.path);
    } else if (items.isEmpty && _isRestrictedAndroidPath(tab.path)) {
      final hasSaf = await NativeChannel.hasSafAccess(tab.path);
      if (hasSaf) {
        _safRequiredPaths.remove(tab.path);
        items = await NativeChannel.listSafDirectory(tab.path);
        items.sort((a, b) {
          if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      } else {
        _safRequiredPaths.add(tab.path);
      }
    } else {
      _safRequiredPaths.remove(tab.path);
    }

    // Float pinned items to the very top!
    if (pinnedPaths.isNotEmpty && items.isNotEmpty) {
      final pinned = <FileItem>[];
      final rest = <FileItem>[];
      for (final it in items) {
        if (pinnedPaths.contains(it.path)) {
          pinned.add(it);
        } else {
          rest.add(it);
        }
      }
      items = [...pinned, ...rest];
    }

    _tabItemsCache[tab.id] = items;
    _loadingTabIds.remove(tab.id);
    notifyListeners();
  }

  Future<void> requestSafForPath(String path) async {
    final granted = await NativeChannel.requestSafAccess(path);
    if (granted) {
      _safRequiredPaths.remove(path);
      await refreshCurrentDir();
    }
  }

  bool isPinned(String path) => pinnedPaths.contains(path);

  Future<void> togglePin(String path) async {
    if (pinnedPaths.contains(path)) {
      pinnedPaths.remove(path);
    } else {
      pinnedPaths.insert(0, path);
    }
    _prefs?.setStringList('pinnedPaths', pinnedPaths);
    await refreshAllLocalTabs();
  }

  Future<void> refreshAllLocalTabs() async {
    storageInfo = await NativeChannel.getStorageInfo();
    for (final tab in tabs) {
      if (tab.kind == TabKind.local) {
        await loadDirectoryForTab(tab);
      }
    }
    notifyListeners();
  }

  Future<void> refreshCurrentDir() async {
    storageInfo = await NativeChannel.getStorageInfo();
    if (activeTab.kind == TabKind.local) {
      await loadDirectoryForTab(activeTab);
    } else {
      _loadRecentPreview();
      notifyListeners();
    }
  }

  // --- View & Sort ---
  void setViewMode(ViewMode mode) {
    viewMode = mode;
    _prefs?.setInt('viewMode', mode.index);
    notifyListeners();
  }

  Future<void> setSort(SortField field, bool ascending) async {
    sortField = field;
    sortAscending = ascending;
    _prefs?.setInt('sortField', field.index);
    _prefs?.setBool('sortAscending', ascending);
    notifyListeners();
    await refreshAllLocalTabs();
  }

  // --- Toggles & Theme ---
  Future<void> setShowHiddenFiles(bool value) async {
    showHiddenFiles = value;
    _prefs?.setBool('showHiddenFiles', value);
    notifyListeners();
    await refreshAllLocalTabs();
  }

  void setIgnoreNomedia(bool value) {
    ignoreNomedia = value;
    _prefs?.setBool('ignoreNomedia', value);
    notifyListeners();
  }

  void setUseRecycleBin(bool value) {
    useRecycleBin = value;
    _prefs?.setBool('useRecycleBin', value);
    notifyListeners();
  }

  void setThemePreset(AppThemePreset preset) {
    themePreset = preset;
    _prefs?.setInt('themePreset', preset.index);
    notifyListeners();
  }

  // --- Selection ---
  void toggleSelect(String path) {
    if (selectedPaths.contains(path)) {
      selectedPaths.remove(path);
    } else {
      selectedPaths.add(path);
    }
    notifyListeners();
  }

  void selectAll() {
    selectedPaths
      ..clear()
      ..addAll(currentItems.map((e) => e.path));
    notifyListeners();
  }

  void selectRange() {
    final items = currentItems;
    if (items.isEmpty || selectedPaths.isEmpty) return;
    int first = -1;
    int last = -1;
    for (int i = 0; i < items.length; i++) {
      if (selectedPaths.contains(items[i].path)) {
        if (first == -1) first = i;
        last = i;
      }
    }
    if (first != -1 && last > first) {
      for (int i = first; i <= last; i++) {
        selectedPaths.add(items[i].path);
      }
      notifyListeners();
    }
  }

  void clearSelection() {
    if (selectedPaths.isEmpty) return;
    selectedPaths.clear();
    notifyListeners();
  }

  // --- Clipboard & Drag-Move ---
  void copySelected() {
    if (selectedPaths.isEmpty) return;
    clipboardPaths = selectedPaths.toList();
    clipboardOp = ClipboardOperation.copy;
    clearSelection();
  }

  void cutSelected() {
    if (selectedPaths.isEmpty) return;
    clipboardPaths = selectedPaths.toList();
    clipboardOp = ClipboardOperation.cut;
    clearSelection();
  }

  void clearClipboard() {
    clipboardPaths = [];
    clipboardOp = null;
    notifyListeners();
  }

  Future<String?> pasteHere() async {
    if (!hasClipboard || activeTab.kind != TabKind.local) return null;
    final dest = activeTab.path;
    final isMove = clipboardOp == ClipboardOperation.cut;
    final sources = List<String>.from(clipboardPaths);
    clearClipboard();
    opMinimized = false;
    await NativeChannel.startFileOperation(
      op: isMove ? 'move' : 'copy',
      sources: sources,
      dest: dest,
    );
    return isMove ? 'بدأ النقل في الخلفية...' : 'بدأ النسخ في الخلفية...';
  }

  Future<void> moveItemsToFolder(List<String> sources, String targetFolder) async {
    final valid = sources.where((s) => s != targetFolder).toList();
    if (valid.isEmpty) return;
    clearSelection();
    opMinimized = false;
    await NativeChannel.startFileOperation(
      op: 'move',
      sources: valid,
      dest: targetFolder,
    );
  }

  // --- Delete ---
  Future<void> deletePaths(List<String> paths, {bool forcePermanent = false}) async {
    if (paths.isEmpty) return;
    if (useRecycleBin && !forcePermanent) {
      await RecycleService.moveToRecycleBin(rootPath, paths);
      clearSelection();
      await refreshAllLocalTabs();
    } else {
      clearSelection();
      opMinimized = false;
      await NativeChannel.startFileOperation(
        op: 'delete',
        sources: paths,
      );
    }
  }

  // --- Favorites & History ---
  void toggleFavorite(String path) {
    if (favorites.contains(path)) {
      favorites.remove(path);
    } else {
      favorites.insert(0, path);
    }
    _prefs?.setStringList('favorites', favorites);
    notifyListeners();
  }

  bool isFavorite(String path) => favorites.contains(path);

  void recordHistory(String path) {
    history.remove(path);
    history.insert(0, path);
    if (history.length > 40) {
      history = history.sublist(0, 40);
    }
    _prefs?.setStringList('history', history);
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    _prefs?.setStringList('history', history);
    notifyListeners();
  }

  List<String> get existingHistory => history
      .where((e) => FileSystemEntity.typeSync(e) != FileSystemEntityType.notFound)
      .toList();
}
