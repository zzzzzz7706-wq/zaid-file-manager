import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/file_item.dart';
import '../services/file_service.dart';
import '../services/native_channel.dart';
import '../services/recycle_service.dart';
import '../services/wifi_server_service.dart';
import '../theme/app_theme.dart';

class FileManagerController extends ChangeNotifier {
  SharedPreferences? _prefs;
  final WifiServerService wifiServer = WifiServerService();

  bool hasPermission = false;
  StorageInfo storageInfo = StorageInfo.empty;

  // Settings
  ViewMode viewMode = ViewMode.mediumIcons;
  SortField sortField = SortField.name;
  bool sortAscending = true;
  bool showHiddenFiles = false;
  bool ignoreNomedia = false;
  bool useRecycleBin = true;
  ThemeMode themeMode = ThemeMode.light;
  Color accentColor = AppTheme.esBlue;

  // Multi-tab browsing
  final List<TabItem> tabs = [
    TabItem(
      id: 'home',
      kind: TabKind.home,
      path: '',
      title: 'الصفحة الرئيسية',
    ),
  ];
  int activeTabIndex = 0;

  // Current directory browser state
  List<FileItem> currentItems = [];
  bool isLoadingDir = false;

  // Selection & clipboard
  final Set<String> selectedPaths = {};
  List<String> clipboardPaths = [];
  ClipboardOperation? clipboardOp;

  // Bookmarks & history
  List<String> favorites = [];
  List<String> history = [];

  TabItem get activeTab => tabs[activeTabIndex];
  bool get isSelectionMode => selectedPaths.isNotEmpty;
  bool get hasClipboard => clipboardPaths.isNotEmpty && clipboardOp != null;
  String get rootPath => storageInfo.rootPath;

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
    final themeIdx = _prefs!.getInt('themeMode') ?? 1;
    themeMode = ThemeMode.values[themeIdx.clamp(0, ThemeMode.values.length - 1)];
    final colorVal = _prefs!.getInt('accentColor');
    if (colorVal != null) {
      accentColor = Color(colorVal);
    }
    favorites = _prefs!.getStringList('favorites') ?? [];
    history = _prefs!.getStringList('history') ?? [];

    await refreshPermissionAndStorage();
  }

  Future<void> refreshPermissionAndStorage() async {
    hasPermission = await NativeChannel.hasStoragePermission();
    storageInfo = await NativeChannel.getStorageInfo();
    if (favorites.isEmpty && storageInfo.rootPath.isNotEmpty) {
      final root = storageInfo.rootPath;
      favorites = [
        p.join(root, 'Download'),
        p.join(root, 'DCIM'),
        p.join(root, 'Documents'),
        p.join(root, 'Pictures'),
      ];
    }
    notifyListeners();
    if (activeTab.kind == TabKind.local) {
      await loadDirectory(activeTab.path);
    }
  }

  Future<void> requestPermission() async {
    await NativeChannel.requestStoragePermission();
  }

  // --- Tabs ---
  void openHomeTab() {
    clearSelection();
    final idx = tabs.indexWhere((t) => t.kind == TabKind.home);
    if (idx != -1) {
      activeTabIndex = idx;
      notifyListeners();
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
      notifyListeners();
    }
  }

  Future<void> openLocalPath(String dirPath, {bool newTab = false}) async {
    clearSelection();
    final normalized = dirPath.isEmpty ? rootPath : dirPath;
    if (!newTab && activeTab.kind == TabKind.local) {
      activeTab.path = normalized;
      activeTab.title = normalized == rootPath ? 'محلي' : p.basename(normalized);
      notifyListeners();
      await loadDirectory(normalized);
      return;
    }

    if (!newTab) {
      final existingIdx = tabs.indexWhere((t) => t.kind == TabKind.local);
      if (existingIdx != -1) {
        activeTabIndex = existingIdx;
        tabs[existingIdx].path = normalized;
        tabs[existingIdx].title =
            normalized == rootPath ? 'محلي' : p.basename(normalized);
        notifyListeners();
        await loadDirectory(normalized);
        return;
      }
    }

    final tab = TabItem(
      id: 'tab_${DateTime.now().microsecondsSinceEpoch}',
      kind: TabKind.local,
      path: normalized,
      title: normalized == rootPath ? 'محلي' : p.basename(normalized),
    );
    tabs.add(tab);
    activeTabIndex = tabs.length - 1;
    notifyListeners();
    await loadDirectory(normalized);
  }

  Future<void> switchTab(int index) async {
    if (index < 0 || index >= tabs.length) return;
    clearSelection();
    activeTabIndex = index;
    notifyListeners();
    if (activeTab.kind == TabKind.local) {
      await loadDirectory(activeTab.path);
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
    tabs.removeAt(index);
    if (activeTabIndex >= tabs.length) {
      activeTabIndex = tabs.length - 1;
    }
    notifyListeners();
    if (activeTab.kind == TabKind.local) {
      await loadDirectory(activeTab.path);
    }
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
  Future<void> loadDirectory(String dirPath) async {
    isLoadingDir = true;
    notifyListeners();
    final items = await FileService.listDirectory(
      dirPath,
      showHidden: showHiddenFiles,
      sortField: sortField,
      ascending: sortAscending,
    );
    currentItems = items;
    isLoadingDir = false;
    notifyListeners();
  }

  Future<void> refreshCurrentDir() async {
    storageInfo = await NativeChannel.getStorageInfo();
    if (activeTab.kind == TabKind.local) {
      await loadDirectory(activeTab.path);
    } else {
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
    if (activeTab.kind == TabKind.local) {
      await loadDirectory(activeTab.path);
    }
  }

  // --- Toggles & Theme ---
  Future<void> setShowHiddenFiles(bool value) async {
    showHiddenFiles = value;
    _prefs?.setBool('showHiddenFiles', value);
    notifyListeners();
    if (activeTab.kind == TabKind.local) {
      await loadDirectory(activeTab.path);
    }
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

  void setThemeMode(ThemeMode mode) {
    themeMode = mode;
    _prefs?.setInt('themeMode', mode.index);
    notifyListeners();
  }

  void setAccentColor(Color color) {
    accentColor = color;
    _prefs?.setInt('accentColor', color.toARGB32());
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

  void clearSelection() {
    if (selectedPaths.isEmpty) return;
    selectedPaths.clear();
    notifyListeners();
  }

  // --- Clipboard ---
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

  Future<void> pasteHere() async {
    if (!hasClipboard || activeTab.kind != TabKind.local) return;
    final dest = activeTab.path;
    final isMove = clipboardOp == ClipboardOperation.cut;
    final sources = List<String>.from(clipboardPaths);
    clearClipboard();
    await FileService.copyOrMove(sources, dest, isMove: isMove);
    await refreshCurrentDir();
  }

  // --- Delete ---
  Future<void> deletePaths(List<String> paths, {bool forcePermanent = false}) async {
    if (paths.isEmpty) return;
    if (useRecycleBin && !forcePermanent) {
      await RecycleService.moveToRecycleBin(rootPath, paths);
    } else {
      for (final path in paths) {
        await FileService.deletePermanently(path);
      }
    }
    clearSelection();
    await refreshCurrentDir();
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
