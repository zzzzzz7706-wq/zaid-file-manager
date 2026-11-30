import 'package:flutter/services.dart';
import '../models/file_item.dart';

class NativeChannel {
  static const MethodChannel _channel =
      MethodChannel('com.zaid.filemanager/native');

  static final Map<String, String?> _thumbCache = {};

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

  static Future<List<InstalledAppInfo>> getInstalledApps() async {
    try {
      final raw = await _channel.invokeListMethod<dynamic>('getInstalledApps');
      if (raw == null) return [];
      return raw.map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        return InstalledAppInfo(
          name: m['name'] as String? ?? '',
          packageName: m['packageName'] as String? ?? '',
          versionName: m['versionName'] as String? ?? '',
          apkPath: m['apkPath'] as String? ?? '',
          sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
        );
      }).toList();
    } catch (_) {
      return [];
    }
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
}
