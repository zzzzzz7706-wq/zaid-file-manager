import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import 'path_resolver.dart';

class FolderUsage {
  final String name;
  final String path;
  final int sizeBytes;
  final int fileCount;

  const FolderUsage({
    required this.name,
    required this.path,
    required this.sizeBytes,
    required this.fileCount,
  });
}

class DiskTreeNode {
  final String name;
  final String path;
  final bool isDirectory;
  int sizeBytes;
  int fileCount;
  int folderCount;
  final DateTime modified;
  final String extension;
  final List<DiskTreeNode> children;

  DiskTreeNode({
    required this.name,
    required this.path,
    required this.isDirectory,
    required this.sizeBytes,
    required this.fileCount,
    required this.folderCount,
    required this.modified,
    required this.extension,
    required this.children,
  });

  FileItem toFileItem() => FileItem(
        path: path,
        name: name,
        isDirectory: isDirectory,
        size: sizeBytes,
        modified: modified,
        itemCount: isDirectory ? (folderCount + fileCount) : -1,
        extension: extension,
      );
}

class ScanProgress {
  final int scannedFiles;
  final int scannedFolders;
  final int scannedBytes;
  final String currentFolder;

  const ScanProgress({
    required this.scannedFiles,
    required this.scannedFolders,
    required this.scannedBytes,
    required this.currentFolder,
  });
}

class AnalysisReport {
  final DiskTreeNode rootNode;
  final int imagesBytes;
  final int videosBytes;
  final int audioBytes;
  final int documentsBytes;
  final int archivesBytes;
  final int apksBytes;
  final int otherBytes;
  final List<FolderUsage> topFolders;
  final List<FileItem> largeFiles;
  final List<String> junkFiles;
  final List<String> emptyFolders;
  final int junkBytes;

  const AnalysisReport({
    required this.rootNode,
    required this.imagesBytes,
    required this.videosBytes,
    required this.audioBytes,
    required this.documentsBytes,
    required this.archivesBytes,
    required this.apksBytes,
    required this.otherBytes,
    required this.topFolders,
    required this.largeFiles,
    required this.junkFiles,
    required this.emptyFolders,
    required this.junkBytes,
  });

  int get totalScannedBytes =>
      imagesBytes +
      videosBytes +
      audioBytes +
      documentsBytes +
      archivesBytes +
      apksBytes +
      otherBytes;
}

class _ScanIsolateArgs {
  final String rootPath;
  final bool showHidden;
  final SendPort sendPort;

  const _ScanIsolateArgs({
    required this.rootPath,
    required this.showHidden,
    required this.sendPort,
  });
}

class AnalyzerService {
  static final Map<String, AnalysisReport> _cache = {};

  static AnalysisReport? getCachedReport(String rootPath) =>
      _cache[PathResolver.toCleanPath(rootPath)];

  static void invalidateCache([String? rootPath]) {
    if (rootPath == null) {
      _cache.clear();
    } else {
      _cache.remove(PathResolver.toCleanPath(rootPath));
    }
  }

  static DiskTreeNode? findNodeByPath(DiskTreeNode root, String targetCleanPath) {
    final cleanTarget = PathResolver.toCleanPath(targetCleanPath);
    if (root.path == cleanTarget) return root;
    if (!cleanTarget.startsWith('${root.path}/')) return null;

    DiskTreeNode current = root;
    final rel = cleanTarget.substring(root.path.length + 1);
    final parts = rel.split('/').where((s) => s.isNotEmpty);
    for (final seg in parts) {
      DiskTreeNode? next;
      for (final child in current.children) {
        if (child.name == seg) {
          next = child;
          break;
        }
      }
      if (next == null) return null;
      current = next;
    }
    return current;
  }

  /// Fast O(depth) in-memory tree update when items are deleted or moved out.
  static void removePathsFromReport(AnalysisReport report, Set<String> rawPaths) {
    final targets = rawPaths.map(PathResolver.toCleanPath).toSet();

    (int removedBytes, int removedFiles, int removedDirs) prune(DiskTreeNode node) {
      if (!node.isDirectory || node.children.isEmpty) return (0, 0, 0);
      int dBytes = 0;
      int dFiles = 0;
      int dDirs = 0;

      final kept = <DiskTreeNode>[];
      for (final child in node.children) {
        if (targets.contains(child.path)) {
          dBytes += child.sizeBytes;
          if (child.isDirectory) {
            dDirs += 1 + child.folderCount;
            dFiles += child.fileCount;
          } else {
            dFiles += 1;
          }
        } else {
          if (child.isDirectory) {
            final sub = prune(child);
            dBytes += sub.$1;
            dFiles += sub.$2;
            dDirs += sub.$3;
          }
          kept.add(child);
        }
      }

      if (dBytes > 0 || dFiles > 0 || dDirs > 0 || kept.length != node.children.length) {
        node.sizeBytes = (node.sizeBytes - dBytes).clamp(0, 1 << 62);
        node.fileCount = (node.fileCount - dFiles).clamp(0, 1 << 30);
        node.folderCount = (node.folderCount - dDirs).clamp(0, 1 << 30);
        kept.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
        node.children
          ..clear()
          ..addAll(kept);
      }
      return (dBytes, dFiles, dDirs);
    }

    prune(report.rootNode);
    report.largeFiles.removeWhere((f) =>
        targets.contains(f.path) ||
        targets.any((t) => f.path.startsWith('$t/')));
  }

  static Future<List<FileItem>> scanCategory(
    String rootPath,
    FileCategory category, {
    bool ignoreNomedia = false,
  }) async {
    return Isolate.run(() {
      final List<FileItem> results = [];
      final now = DateTime.now();

      void walk(Directory dir, int depth) {
        if (depth > 8) return;
        try {
          final entries = dir.listSync(followLinks: false);
          if (!ignoreNomedia &&
              (category == FileCategory.images ||
                  category == FileCategory.videos ||
                  category == FileCategory.music)) {
            final hasNomedia =
                entries.any((e) => p.basename(e.path) == '.nomedia');
            if (hasNomedia) return;
          }
          for (final entity in entries) {
            final name = p.basename(entity.path);
            if (name.startsWith('.')) continue;
            if (depth == 0 && name == 'Android') continue;

            if (entity is Directory) {
              walk(entity, depth + 1);
            } else if (entity is File) {
              try {
                final stat = entity.statSync();
                final item = FileItem.fromEntity(entity, stat: stat);
                bool match = false;
                switch (category) {
                  case FileCategory.images:
                    match = item.isImage;
                    break;
                  case FileCategory.videos:
                    match = item.isVideo;
                    break;
                  case FileCategory.documents:
                    match = item.isDocument;
                    break;
                  case FileCategory.music:
                    match = item.isAudio;
                    break;
                  case FileCategory.apps:
                    match = item.isApk;
                    break;
                  case FileCategory.archives:
                    match = item.isArchive;
                    break;
                  case FileCategory.recent:
                    match = now.difference(item.modified).inDays <= 14;
                    break;
                  case FileCategory.largeFiles:
                    match = item.size >= 20 * 1024 * 1024;
                    break;
                }
                if (match) results.add(item);
              } catch (_) {}
            }
          }
        } catch (_) {}
      }

      walk(Directory(rootPath), 0);

      if (category == FileCategory.largeFiles) {
        results.sort((a, b) => b.size.compareTo(a.size));
      } else {
        results.sort((a, b) => b.modified.compareTo(a.modified));
      }
      return results;
    });
  }

  static Future<AnalysisReport> analyzeStorage(
    String rootPath, {
    bool showHidden = true,
    bool forceRefresh = false,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    final cleanRoot = PathResolver.toCleanPath(rootPath);
    if (!forceRefresh && _cache.containsKey(cleanRoot)) {
      return _cache[cleanRoot]!;
    }

    final receivePort = ReceivePort();
    final completer = Completer<AnalysisReport>();

    receivePort.listen((msg) {
      if (msg is ScanProgress) {
        onProgress?.call(msg);
      } else if (msg is AnalysisReport) {
        _cache[cleanRoot] = msg;
        if (!completer.isCompleted) completer.complete(msg);
        receivePort.close();
      }
    });

    await Isolate.spawn(
      _scanEntryPoint,
      _ScanIsolateArgs(
        rootPath: cleanRoot,
        showHidden: showHidden,
        sendPort: receivePort.sendPort,
      ),
    );

    return completer.future;
  }

  static void _scanEntryPoint(_ScanIsolateArgs args) {
    int images = 0,
        videos = 0,
        audio = 0,
        docs = 0,
        archives = 0,
        apks = 0,
        other = 0;
    int junkBytes = 0;
    int scannedFiles = 0;
    int scannedFolders = 0;
    int scannedBytes = 0;
    int lastEmitMs = 0;

    final List<FileItem> largeFiles = [];
    final List<String> junkFiles = [];
    final List<String> emptyFolders = [];

    void maybeEmitProgress(String folderName) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (nowMs - lastEmitMs >= 160) {
        lastEmitMs = nowMs;
        args.sendPort.send(ScanProgress(
          scannedFiles: scannedFiles,
          scannedFolders: scannedFolders,
          scannedBytes: scannedBytes,
          currentFolder: folderName,
        ));
      }
    }

    DiskTreeNode buildNode(String cleanDirPath, String dirName, int depth) {
      scannedFolders++;
      maybeEmitProgress(dirName);

      final children = <DiskTreeNode>[];
      int totalBytes = 0;
      int totalFiles = 0;
      int totalSubfolders = 0;
      DateTime dirModified = DateTime.fromMillisecondsSinceEpoch(0);

      if (depth <= 14) {
        final fsPath = PathResolver.toFsPath(cleanDirPath);
        final dir = Directory(fsPath);
        List<FileSystemEntity> entries = const [];
        try {
          dirModified = dir.statSync().modified;
          entries = dir.listSync(followLinks: false);
        } catch (_) {}

        if (entries.isEmpty && depth >= 1 && !PathResolver.isRestrictedAndroidPath(cleanDirPath)) {
          emptyFolders.add(cleanDirPath);
        }

        for (final entity in entries) {
          final rawName = p.basename(entity.path);
          final cleanName = PathResolver.toCleanPath(rawName);
          if (cleanName == '.ZaidRecycleBin') continue;
          if (!args.showHidden && cleanName.startsWith('.')) continue;

          final childCleanPath = '$cleanDirPath/$cleanName';

          if (entity is Directory) {
            final subNode = buildNode(childCleanPath, cleanName, depth + 1);
            children.add(subNode);
            totalBytes += subNode.sizeBytes;
            totalFiles += subNode.fileCount;
            totalSubfolders += 1 + subNode.folderCount;
          } else if (entity is File) {
            try {
              final stat = entity.statSync();
              final size = stat.size;
              final ext = p
                  .extension(cleanName)
                  .toLowerCase()
                  .replaceFirst('.', '');

              final fileNode = DiskTreeNode(
                name: cleanName,
                path: childCleanPath,
                isDirectory: false,
                sizeBytes: size,
                fileCount: 1,
                folderCount: 0,
                modified: stat.modified,
                extension: ext,
                children: const [],
              );
              children.add(fileNode);

              totalBytes += size;
              totalFiles += 1;
              scannedFiles += 1;
              scannedBytes += size;

              if (FileItem.imageExtensions.contains(ext)) {
                images += size;
              } else if (FileItem.videoExtensions.contains(ext)) {
                videos += size;
              } else if (FileItem.audioExtensions.contains(ext)) {
                audio += size;
              } else if (FileItem.documentExtensions.contains(ext)) {
                docs += size;
              } else if (FileItem.archiveExtensions.contains(ext)) {
                archives += size;
              } else if (ext == 'apk') {
                apks += size;
              } else {
                other += size;
              }

              if (size >= 25 * 1024 * 1024) {
                largeFiles.add(fileNode.toFileItem());
              }

              if ((ext == 'tmp' ||
                      ext == 'temp' ||
                      ext == 'log' ||
                      ext == 'bak') &&
                  !PathResolver.isRestrictedAndroidPath(childCleanPath)) {
                junkFiles.add(childCleanPath);
                junkBytes += size;
              }
            } catch (_) {}
          }
        }
      }

      children.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));

      return DiskTreeNode(
        name: dirName,
        path: cleanDirPath,
        isDirectory: true,
        sizeBytes: totalBytes,
        fileCount: totalFiles,
        folderCount: totalSubfolders,
        modified: dirModified,
        extension: '',
        children: children,
      );
    }

    final rootName = p.basename(args.rootPath).isEmpty
        ? '0'
        : p.basename(args.rootPath);
    final rootNode = buildNode(args.rootPath, rootName, 0);

    largeFiles.sort((a, b) => b.size.compareTo(a.size));

    final topFolders = rootNode.children
        .where((c) => c.isDirectory)
        .take(30)
        .map((c) => FolderUsage(
              name: c.name,
              path: c.path,
              sizeBytes: c.sizeBytes,
              fileCount: c.fileCount,
            ))
        .toList();

    final report = AnalysisReport(
      rootNode: rootNode,
      imagesBytes: images,
      videosBytes: videos,
      audioBytes: audio,
      documentsBytes: docs,
      archivesBytes: archives,
      apksBytes: apks,
      otherBytes: other,
      topFolders: topFolders,
      largeFiles: largeFiles.take(100).toList(),
      junkFiles: junkFiles,
      emptyFolders: emptyFolders,
      junkBytes: junkBytes,
    );

    Isolate.exit(args.sendPort, report);
  }
}
