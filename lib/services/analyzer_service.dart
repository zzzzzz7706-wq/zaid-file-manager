import 'dart:io';
import 'dart:isolate';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';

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

class AnalysisReport {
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

class AnalyzerService {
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
                    match = item.size >= 20 * 1024 * 1024; // >= 20 MB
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

  static Future<AnalysisReport> analyzeStorage(String rootPath) async {
    return Isolate.run(() {
      int images = 0,
          videos = 0,
          audio = 0,
          docs = 0,
          archives = 0,
          apks = 0,
          other = 0;
      int junkBytes = 0;
      final List<FileItem> largeFiles = [];
      final List<String> junkFiles = [];
      final List<String> emptyFolders = [];
      final Map<String, int> folderSizes = {};
      final Map<String, int> folderCounts = {};

      final rootDir = Directory(rootPath);
      if (!rootDir.existsSync()) {
        return const AnalysisReport(
          imagesBytes: 0,
          videosBytes: 0,
          audioBytes: 0,
          documentsBytes: 0,
          archivesBytes: 0,
          apksBytes: 0,
          otherBytes: 0,
          topFolders: [],
          largeFiles: [],
          junkFiles: [],
          emptyFolders: [],
          junkBytes: 0,
        );
      }

      void walk(Directory dir, String topFolderPath, int depth) {
        if (depth > 8) return;
        try {
          final entries = dir.listSync(followLinks: false);
          if (entries.isEmpty && depth >= 1) {
            emptyFolders.add(dir.path);
            return;
          }
          for (final entity in entries) {
            final name = p.basename(entity.path);
            if (name == '.ZaidRecycleBin') continue;
            if (depth == 0 && name == 'Android') continue;

            if (entity is Directory) {
              final tf = depth == 0 ? entity.path : topFolderPath;
              walk(entity, tf, depth + 1);
            } else if (entity is File) {
              try {
                final stat = entity.statSync();
                final item = FileItem.fromEntity(entity, stat: stat);
                final size = item.size;

                if (topFolderPath.isNotEmpty) {
                  folderSizes[topFolderPath] =
                      (folderSizes[topFolderPath] ?? 0) + size;
                  folderCounts[topFolderPath] =
                      (folderCounts[topFolderPath] ?? 0) + 1;
                }

                if (item.isImage) {
                  images += size;
                } else if (item.isVideo) {
                  videos += size;
                } else if (item.isAudio) {
                  audio += size;
                } else if (item.isDocument) {
                  docs += size;
                } else if (item.isArchive) {
                  archives += size;
                } else if (item.isApk) {
                  apks += size;
                } else {
                  other += size;
                }

                if (size >= 30 * 1024 * 1024) {
                  largeFiles.add(item);
                }

                final ext = item.extension;
                if (ext == 'tmp' ||
                    ext == 'temp' ||
                    ext == 'log' ||
                    ext == 'bak' ||
                    name.endsWith('.thumbnails')) {
                  junkFiles.add(entity.path);
                  junkBytes += size;
                }
              } catch (_) {}
            }
          }
        } catch (_) {}
      }

      walk(rootDir, '', 0);

      final topFolders = folderSizes.entries
          .map((e) => FolderUsage(
                name: p.basename(e.key),
                path: e.key,
                sizeBytes: e.value,
                fileCount: folderCounts[e.key] ?? 0,
              ))
          .toList()
        ..sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));

      largeFiles.sort((a, b) => b.size.compareTo(a.size));

      return AnalysisReport(
        imagesBytes: images,
        videosBytes: videos,
        audioBytes: audio,
        documentsBytes: docs,
        archivesBytes: archives,
        apksBytes: apks,
        otherBytes: other,
        topFolders: topFolders.take(25).toList(),
        largeFiles: largeFiles.take(50).toList(),
        junkFiles: junkFiles,
        emptyFolders: emptyFolders,
        junkBytes: junkBytes,
      );
    });
  }
}
