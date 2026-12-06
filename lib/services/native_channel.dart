import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/file_item.dart';
import 'path_resolver.dart';

class NativeChannel {
  static const MethodChannel _channel =
      MethodChannel('com.zaid.filemanager/native');

  static const String noAppSentinel = '__none__';

  static final Map<String, String?> _thumbCache = {};
  static final Map<String, Future<String?>> _pendingIconFutures = {};
  static List<InstalledAppInfo>? _installedAppsCache;
  static Future<List<InstalledAppInfo>>? _installedAppsInFlight;

  static final ValueNotifier<int> folderLinksVersion = ValueNotifier<int>(0);
  static final Map<String, String> _folderAppLinks = {};

  static void setAllFolderAppLinks(Map<String, String> links) {
    _folderAppLinks
      ..clear()
      ..addAll(links);
    folderLinksVersion.value++;
  }

  static void updateFolderAppLink(String folderPath, String? value) {
    final clean = PathResolver.toCleanPath(folderPath);
    if (value == null || value.isEmpty) {
      _folderAppLinks.remove(clean);
    } else {
      _folderAppLinks[clean] = value;
    }
    folderLinksVersion.value++;
  }

  static String? getFolderAppLink(String folderPath) =>
      _folderAppLinks[PathResolver.toCleanPath(folderPath)];

  static List<InstalledAppInfo>? get cachedInstalledApps => _installedAppsCache;

  static Future<bool> hasStoragePermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasStoragePermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestStoragePermission() async {
    try {
      await _channel.invokeMethod('requestStoragePermission');
    } catch (_) {}
  }

  static Future<StorageInfo> getStorageInfo() async {
    try {
      final res =
          await _channel.invokeMapMethod<String, dynamic>('getStorageInfo');
      if (res == null) return StorageInfo.empty;
      return StorageInfo(
        rootPath: res['rootPath'] as String? ?? '/storage/emulated/0',
        totalBytes: (res['totalBytes'] as num?)?.toInt() ?? 0,
        freeBytes: (res['freeBytes'] as num?)?.toInt() ?? 0,
        usedBytes: (res['usedBytes'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return StorageInfo.empty;
    }
  }

  static Future<List<StorageInfo>> getStorageVolumes() async {
    try {
      final raw =
          await _channel.invokeListMethod<dynamic>('getStorageVolumes');
      if (raw == null || raw.isEmpty) return [await getStorageInfo()];
      return raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return StorageInfo(
          rootPath: m['rootPath'] as String? ?? '/storage/emulated/0',
          label: m['label'] as String? ?? 'التخزين الداخلي',
          isRemovable: m['isRemovable'] as bool? ?? false,
          totalBytes: (m['totalBytes'] as num?)?.toInt() ?? 0,
          freeBytes: (m['freeBytes'] as num?)?.toInt() ?? 0,
          usedBytes: (m['usedBytes'] as num?)?.toInt() ?? 0,
        );
      }).toList();
    } catch (_) {
      return [await getStorageInfo()];
    }
  }

  static Future<bool> openFile(String path) async {
    try {
      return await _channel.invokeMethod<bool>('openFile', {'path': path}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> shareFiles(List<String> paths) async {
    try {
      return await _channel.invokeMethod<bool>('shareFiles', {'paths': paths}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<InstalledAppInfo>> getInstalledApps({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _installedAppsCache != null) {
      return _installedAppsCache!;
    }
    if (!forceRefresh && _installedAppsInFlight != null) {
      return _installedAppsInFlight!;
    }

    final future = () async {
      try {
        final raw =
            await _channel.invokeListMethod<dynamic>('getInstalledApps');
        if (raw == null) return <InstalledAppInfo>[];
        final list = raw.map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          final splitsRaw = m['splitApkPaths'] as List<dynamic>?;
          final splits = splitsRaw
                  ?.map((s) => s.toString())
                  .where((s) => s.isNotEmpty)
                  .toList() ??
              const <String>[];
          return InstalledAppInfo(
            name: m['name'] as String? ?? '',
            packageName: m['packageName'] as String? ?? '',
            versionName: m['versionName'] as String? ?? '',
            apkPath: m['apkPath'] as String? ?? '',
            splitApkPaths: splits,
            sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
            isSystemApp: m['isSystemApp'] as bool? ?? false,
          );
        }).toList();
        _installedAppsCache = list;
        return list;
      } catch (_) {
        return _installedAppsCache ?? <InstalledAppInfo>[];
      } finally {
        _installedAppsInFlight = null;
      }
    }();

    _installedAppsInFlight = future;
    return future;
  }

  static String? getCachedPackageIcon(String packageName) =>
      _thumbCache['pkg_icon_$packageName'];

  static Future<String?> getPackageIcon(String packageName) async {
    if (packageName.isEmpty) return null;
    final key = 'pkg_icon_$packageName';
    if (_thumbCache.containsKey(key)) return _thumbCache[key];
    if (_pendingIconFutures.containsKey(key)) return _pendingIconFutures[key]!;

    final fut = () async {
      try {
        final res = await _channel.invokeMethod<String>(
          'getAppIcon',
          {'packageName': packageName},
        );
        _thumbCache[key] = res;
        return res;
      } catch (_) {
        _thumbCache[key] = null;
        return null;
      } finally {
        _pendingIconFutures.remove(key);
      }
    }();

    _pendingIconFutures[key] = fut;
    return fut;
  }

  static Future<String?> backupApp({
    required String packageName,
    required String destDir,
  }) async {
    return _channel.invokeMethod<String>('backupApp', {
      'packageName': packageName,
      'destDir': destDir,
    });
  }

  static Future<bool> openApp(String packageName) async {
    try {
      return await _channel
              .invokeMethod<bool>('openApp', {'packageName': packageName}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> uninstallApp(String packageName) async {
    try {
      return await _channel
              .invokeMethod<bool>('uninstallApp', {'packageName': packageName}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<String> getLocalIpAddress() async {
    try {
      return await _channel.invokeMethod<String>('getLocalIpAddress') ??
          '127.0.0.1';
    } catch (_) {
      return '127.0.0.1';
    }
  }

  static String? getCachedThumb(String path) => _thumbCache[path];

  static Future<String?> getVideoThumbnail(String path) async {
    if (_thumbCache.containsKey(path)) return _thumbCache[path];
    try {
      final res = await _channel
          .invokeMethod<String>('getVideoThumbnail', {'path': path});
      _thumbCache[path] = res;
      return res;
    } catch (_) {
      _thumbCache[path] = null;
      return null;
    }
  }

  static Future<String?> getApkIcon(String path) async {
    if (_thumbCache.containsKey(path)) return _thumbCache[path];
    try {
      final res =
          await _channel.invokeMethod<String>('getApkIcon', {'path': path});
      _thumbCache[path] = res;
      return res;
    } catch (_) {
      _thumbCache[path] = null;
      return null;
    }
  }

  static Future<bool> audioPlay(String path) async {
    try {
      return await _channel.invokeMethod<bool>('audioPlay', {'path': path}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> audioPause() async {
    try {
      await _channel.invokeMethod('audioPause');
    } catch (_) {}
  }

  static Future<void> audioResume() async {
    try {
      await _channel.invokeMethod('audioResume');
    } catch (_) {}
  }

  static Future<void> audioSeek(int positionMs) async {
    try {
      await _channel.invokeMethod('audioSeek', {'positionMs': positionMs});
    } catch (_) {}
  }

  static Future<void> audioStop() async {
    try {
      await _channel.invokeMethod('audioStop');
    } catch (_) {}
  }

  static Future<Map<String, dynamic>> audioState() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('audioState');
      return res ?? const {};
    } catch (_) {
      return const {};
    }
  }

  static Future<String?> getFolderAppIcon(String folderName) async {
    final key = 'folder_app_$folderName';
    if (_thumbCache.containsKey(key)) return _thumbCache[key];
    try {
      final res = await _channel.invokeMethod<String>(
        'getFolderAppIcon',
        {'folderName': folderName},
      );
      _thumbCache[key] = res;
      return res;
    } catch (_) {
      _thumbCache[key] = null;
      return null;
    }
  }

  static String? getCachedFolderAppIcon(String folderName) =>
      _thumbCache['folder_app_$folderName'];

  static Future<Map<String, dynamic>?> getApkDetails(String path) async {
    try {
      return await _channel
          .invokeMapMethod<String, dynamic>('getApkDetails', {'path': path});
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasSafAccess(String path) async {
    try {
      return await _channel
              .invokeMethod<bool>('hasSafAccess', {'path': path}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestSafAccess(String path) async {
    try {
      return await _channel
              .invokeMethod<bool>('requestSafAccess', {'path': path}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<FileItem>> listSafDirectory(String path) async {
    try {
      final raw = await _channel
          .invokeListMethod<dynamic>('listSafDirectory', {'path': path});
      if (raw == null) return [];
      return raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        final name = m['name'] as String? ?? '';
        final isDir = m['isDirectory'] as bool? ?? false;
        final ext = isDir || !name.contains('.')
            ? ''
            : name.split('.').last.toLowerCase();
        return FileItem(
          path: m['path'] as String? ?? '$path/$name',
          name: name,
          isDirectory: isDir,
          size: (m['size'] as num?)?.toInt() ?? 0,
          modified: DateTime.fromMillisecondsSinceEpoch(
            (m['modifiedMs'] as num?)?.toInt() ?? 0,
          ),
          extension: ext,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<FileItem>> listAndroidDataFolders(String path) async {
    try {
      final raw = await _channel
          .invokeListMethod<dynamic>('listAndroidDataFolders', {'path': path});
      if (raw == null) return [];
      return raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return FileItem(
          path: m['path'] as String? ?? '',
          name: m['name'] as String? ?? '',
          isDirectory: true,
          size: 0,
          modified: DateTime.fromMillisecondsSinceEpoch(
            (m['modifiedMs'] as num?)?.toInt() ?? 0,
          ),
          extension: '',
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static const EventChannel _progressChannel =
      EventChannel('com.zaid.filemanager/op_progress');

  static Stream<Map<String, dynamic>> get operationProgressStream =>
      _progressChannel
          .receiveBroadcastStream()
          .map((e) => Map<String, dynamic>.from(e as Map));

  static Future<bool> startFileOperation({
    required String op,
    required List<String> sources,
    String dest = '',
  }) async {
    try {
      return await _channel.invokeMethod<bool>('startFileOperation', {
            'op': op,
            'sources': sources,
            'dest': dest,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> cancelFileOperation() async {
    try {
      await _channel.invokeMethod('cancelFileOperation');
    } catch (_) {}
  }

  static Future<List<Map<String, String>>> getAppsForFile(String path) async {
    try {
      final raw = await _channel
          .invokeListMethod<dynamic>('getAppsForFile', {'path': path});
      if (raw == null) return [];
      return raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return {
          'label': m['label']?.toString() ?? '',
          'packageName': m['packageName']?.toString() ?? '',
          'activityName': m['activityName']?.toString() ?? '',
          'iconPath': m['iconPath']?.toString() ?? '',
        };
      }).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<bool> openFileWithApp({
    required String path,
    required String packageName,
    required String activityName,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('openFileWithApp', {
            'path': path,
            'packageName': packageName,
            'activityName': activityName,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
