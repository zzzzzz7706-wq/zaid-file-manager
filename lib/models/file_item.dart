import 'dart:io';
import 'package:path/path.dart' as p;

enum FileCategory {
  images,
  videos,
  documents,
  music,
  apps,
  archives,
  recent,
  largeFiles,
}

enum ViewMode {
  largeIcons,
  mediumIcons,
  smallIcons,
  largeList,
  mediumList,
  smallList,
  largeDetails,
  mediumDetails,
  smallDetails,
}

enum SortField {
  name,
  type,
  size,
  modified,
}

enum ClipboardOperation {
  copy,
  cut,
}

enum TabKind {
  home,
  local,
}

class TabItem {
  final String id;
  final TabKind kind;
  String path;
  String title;

  TabItem({
    required this.id,
    required this.kind,
    required this.path,
    required this.title,
  });
}

class StorageInfo {
  final String rootPath;
  final String label;
  final bool isRemovable;
  final int totalBytes;
  final int freeBytes;
  final int usedBytes;

  const StorageInfo({
    required this.rootPath,
    this.label = 'التخزين الداخلي',
    this.isRemovable = false,
    required this.totalBytes,
    required this.freeBytes,
    required this.usedBytes,
  });

  double get usedPercent =>
      totalBytes > 0 ? (usedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  int get usedPercentInt => (usedPercent * 100).round();

  static const StorageInfo empty = StorageInfo(
    rootPath: '/storage/emulated/0',
    label: 'التخزين الداخلي',
    isRemovable: false,
    totalBytes: 0,
    freeBytes: 0,
    usedBytes: 0,
  );
}

class InstalledAppInfo {
  final String name;
  final String packageName;
  final String versionName;
  final String apkPath;
  final List<String> splitApkPaths;
  final int sizeBytes;
  final bool isSystemApp;

  const InstalledAppInfo({
    required this.name,
    required this.packageName,
    required this.versionName,
    required this.apkPath,
    this.splitApkPaths = const [],
    required this.sizeBytes,
    this.isSystemApp = false,
  });

  bool get isSplitApk => splitApkPaths.isNotEmpty;
}

class FileItem {
  final String path;
  final String name;
  final bool isDirectory;
  final int size;
  final DateTime modified;
  final int itemCount;
  final String extension;

  const FileItem({
    required this.path,
    required this.name,
    required this.isDirectory,
    required this.size,
    required this.modified,
    this.itemCount = -1,
    required this.extension,
  });

  bool get isHidden => name.startsWith('.');

  bool get isImage => imageExtensions.contains(extension);
  bool get isVideo => videoExtensions.contains(extension);
  bool get isAudio => audioExtensions.contains(extension);
  bool get isDocument => documentExtensions.contains(extension);
  bool get isArchive => archiveExtensions.contains(extension);
  bool get isApk => extension == 'apk';
  bool get isTextEditable => textExtensions.contains(extension);

  static FileItem fromEntity(FileSystemEntity entity, {FileStat? stat}) {
    final s = stat ?? entity.statSync();
    final isDir = s.type == FileSystemEntityType.directory;
    final name = p.basename(entity.path);
    final ext = isDir
        ? ''
        : p.extension(name).toLowerCase().replaceFirst('.', '');
    return FileItem(
      path: entity.path,
      name: name,
      isDirectory: isDir,
      size: isDir ? 0 : s.size,
      modified: s.modified,
      extension: ext,
    );
  }

  static const Set<String> imageExtensions = {
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif', 'ico', 'svg',
  };

  static const Set<String> videoExtensions = {
    'mp4', 'mkv', 'avi', 'mov', 'wmv', 'flv', 'webm', '3gp', 'm4v', 'ts',
  };

  static const Set<String> audioExtensions = {
    'mp3', 'wav', 'aac', 'flac', 'ogg', 'm4a', 'wma', 'opus', 'amr',
  };

  static const Set<String> documentExtensions = {
    'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'rtf', 'csv',
    'md', 'odt', 'ods', 'epub', 'json', 'xml', 'html', 'htm',
  };

  static const Set<String> archiveExtensions = {
    'zip', 'apks', 'rar', '7z', 'tar', 'gz', 'tgz', 'bz2', 'xz',
  };

  static const Set<String> textExtensions = {
    'txt', 'md', 'json', 'xml', 'yaml', 'yml', 'ini', 'cfg', 'conf', 'log',
    'csv', 'html', 'htm', 'css', 'js', 'ts', 'dart', 'py', 'java', 'kt',
    'c', 'cpp', 'h', 'sh', 'bash', 'gradle', 'properties', 'sql', 'env',
  };
}

class FormatUtils {
  static final RegExp _arabicRegex = RegExp(r'[\u0600-\u06FF]');

  static bool hasArabic(String input) => _arabicRegex.hasMatch(input);

  static String toEnglishDigits(String input) {
    const ar = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    const fa = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    var out = input;
    for (int i = 0; i < 10; i++) {
      out = out.replaceAll(ar[i], '$i').replaceAll(fa[i], '$i');
    }
    return out;
  }

  static String formatSize(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    double value = bytes.toDouble();
    int unitIndex = 0;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    if (unitIndex == 0) return toEnglishDigits('$bytes B');
    return toEnglishDigits(
        '${value.toStringAsFixed(value >= 100 ? 0 : 2)} ${units[unitIndex]}');
  }

  static String formatDate(DateTime dt) {
    String two(int n) => n < 10 ? '0$n' : '$n';
    return toEnglishDigits(
        '${dt.year}/${two(dt.month)}/${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}');
  }

  static String formatShortDate(DateTime dt) {
    String two(int n) => n < 10 ? '0$n' : '$n';
    return toEnglishDigits('${dt.year}/${two(dt.month)}/${two(dt.day)}');
  }
}
