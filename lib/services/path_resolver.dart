import 'dart:io';

class PathResolver {
  static const List<String> _zwChars = ['\u200b', '\u200c', '\u200d', '\ufeff'];
  static final RegExp _cleanRegex = RegExp('[\u200b\u200c\u200d\ufeff]');
  static final RegExp _restrictedRegex =
      RegExp(r'/Android/(data|obb)(/|$)', caseSensitive: false);
  static final RegExp _dataSegRegex =
      RegExp(r'/Android/data(/|$)', caseSensitive: false);
  static final RegExp _obbSegRegex =
      RegExp(r'/Android/obb(/|$)', caseSensitive: false);

  static String? _workingZw;

  static String toCleanPath(String path) => path.replaceAll(_cleanRegex, '');

  static bool isRestrictedAndroidPath(String path) =>
      _restrictedRegex.hasMatch(toCleanPath(path).replaceAll('\\', '/'));

  static String _injectZw(String clean, String zw) {
    return clean
        .replaceFirstMapped(_dataSegRegex, (m) => '/Android/${zw}data${m[1]}')
        .replaceFirstMapped(_obbSegRegex, (m) => '/Android/${zw}obb${m[1]}');
  }

  static String toFsPath(String rawPath) {
    final clean = toCleanPath(rawPath);
    if (!_restrictedRegex.hasMatch(clean)) return clean;

    // Fast path if we already verified a working zero-width bypass char on this device
    if (_workingZw != null) {
      return _injectZw(clean, _workingZw!);
    }

    // Check plain access first (Android <= 10)
    try {
      final plainType = FileSystemEntity.typeSync(clean);
      if (plainType == FileSystemEntityType.directory) {
        Directory(clean).listSync(followLinks: false);
        return clean;
      } else if (plainType == FileSystemEntityType.file) {
        final raf = File(clean).openSync();
        raf.closeSync();
        return clean;
      }
    } catch (_) {}

    // Probe zero-width casefold characters (works on Android 11-16 ext4/f2fs)
    for (final zw in _zwChars) {
      final candidate = _injectZw(clean, zw);
      try {
        final type = FileSystemEntity.typeSync(candidate);
        if (type == FileSystemEntityType.directory) {
          Directory(candidate).listSync(followLinks: false);
          _workingZw = zw;
          return candidate;
        } else if (type == FileSystemEntityType.file) {
          _workingZw = zw;
          return candidate;
        }
        // Check parent when creating a new file/folder
        final lastSlash = candidate.lastIndexOf('/');
        if (lastSlash > 0) {
          final parent = candidate.substring(0, lastSlash);
          Directory(parent).listSync(followLinks: false);
          _workingZw = zw;
          return candidate;
        }
      } catch (_) {}
    }

    return _injectZw(clean, '\u200b');
  }
}
