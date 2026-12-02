import 'dart:io';
import 'dart:isolate';
import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import 'path_resolver.dart';

class FileService {
  static Future<List<FileItem>> listDirectory(
    String dirPath, {
    required bool showHidden,
    required SortField sortField,
    required bool ascending,
  }) async {
    return Isolate.run(() {
      final fsDirPath = PathResolver.toFsPath(dirPath);
      final dir = Directory(fsDirPath);
      if (!dir.existsSync()) return <FileItem>[];
      final List<FileItem> items = [];
      try {
        for (final entity in dir.listSync(followLinks: false)) {
          final cleanPath = PathResolver.toCleanPath(entity.path);
          final name = p.basename(cleanPath);
          if (!showHidden && name.startsWith('.')) continue;
          try {
            final stat = entity.statSync();
            final isDir = stat.type == FileSystemEntityType.directory;
            final ext = isDir
                ? ''
                : p.extension(name).toLowerCase().replaceFirst('.', '');
            items.add(FileItem(
              path: cleanPath,
              name: name,
              isDirectory: isDir,
              size: isDir ? 0 : stat.size,
              modified: stat.modified,
              extension: ext,
            ));
          } catch (_) {}
        }
      } catch (_) {}
      _sortItems(items, sortField, ascending);
      return items;
    });
  }

  static void _sortItems(
    List<FileItem> items,
    SortField field,
    bool ascending,
  ) {
    items.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      int cmp;
      switch (field) {
        case SortField.name:
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          break;
        case SortField.type:
          cmp = a.extension.compareTo(b.extension);
          if (cmp == 0) {
            cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }
          break;
        case SortField.size:
          cmp = a.size.compareTo(b.size);
          if (cmp == 0) {
            cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          }
          break;
        case SortField.modified:
          cmp = a.modified.compareTo(b.modified);
          break;
      }
      return ascending ? cmp : -cmp;
    });
  }

  static Future<void> createFolder(String parentPath, String name) async {
    final fsParent = PathResolver.toFsPath(parentPath);
    final target = Directory(p.join(fsParent, name.trim()));
    if (!await target.exists()) {
      await target.create(recursive: true);
    }
  }

  static Future<void> createFile(String parentPath, String name) async {
    final fsParent = PathResolver.toFsPath(parentPath);
    final target = File(p.join(fsParent, name.trim()));
    if (!await target.exists()) {
      await target.create(recursive: true);
    }
  }

  static Future<String> renameItem(String oldPath, String newName) async {
    final fsOld = PathResolver.toFsPath(oldPath);
    final parent = p.dirname(fsOld);
    final newFsPath = p.join(parent, newName.trim());
    final type = FileSystemEntity.typeSync(fsOld);
    if (type == FileSystemEntityType.directory) {
      await Directory(fsOld).rename(newFsPath);
    } else {
      await File(fsOld).rename(newFsPath);
    }
    return PathResolver.toCleanPath(newFsPath);
  }

  static Future<void> deletePermanently(String targetPath) async {
    final fsPath = PathResolver.toFsPath(targetPath);
    final type = FileSystemEntity.typeSync(fsPath);
    if (type == FileSystemEntityType.directory) {
      await Directory(fsPath).delete(recursive: true);
    } else if (type == FileSystemEntityType.file) {
      await File(fsPath).delete();
    }
  }

  static String _uniqueDestination(String destDir, String baseName) {
    String candidate = p.join(destDir, baseName);
    if (FileSystemEntity.typeSync(candidate) == FileSystemEntityType.notFound) {
      return candidate;
    }
    final ext = p.extension(baseName);
    final stem = ext.isEmpty
        ? baseName
        : baseName.substring(0, baseName.length - ext.length);
    int counter = 1;
    while (true) {
      candidate = p.join(destDir, '$stem ($counter)$ext');
      if (FileSystemEntity.typeSync(candidate) ==
          FileSystemEntityType.notFound) {
        return candidate;
      }
      counter++;
    }
  }

  static Future<void> copyOrMove(
    List<String> sourcePaths,
    String destinationDir, {
    required bool isMove,
  }) async {
    await Isolate.run(() {
      final fsDestDir = PathResolver.toFsPath(destinationDir);
      for (final rawSrc in sourcePaths) {
        final src = PathResolver.toFsPath(rawSrc);
        final name = PathResolver.toCleanPath(p.basename(src));
        final dest = _uniqueDestination(fsDestDir, name);
        final type = FileSystemEntity.typeSync(src);
        if (type == FileSystemEntityType.file) {
          if (isMove) {
            try {
              File(src).renameSync(dest);
            } catch (_) {
              File(src).copySync(dest);
              File(src).deleteSync();
            }
          } else {
            File(src).copySync(dest);
          }
        } else if (type == FileSystemEntityType.directory) {
          if (dest == src || dest.startsWith('$src${Platform.pathSeparator}')) {
            continue;
          }
          if (isMove) {
            try {
              Directory(src).renameSync(dest);
            } catch (_) {
              _copyDirectorySync(Directory(src), Directory(dest));
              Directory(src).deleteSync(recursive: true);
            }
          } else {
            _copyDirectorySync(Directory(src), Directory(dest));
          }
        }
      }
    });
  }

  static void _copyDirectorySync(Directory source, Directory destination) {
    if (!destination.existsSync()) {
      destination.createSync(recursive: true);
    }
    for (final entity in source.listSync(followLinks: false)) {
      final newPath = p.join(
        destination.path,
        PathResolver.toCleanPath(p.basename(entity.path)),
      );
      if (entity is File) {
        entity.copySync(newPath);
      } else if (entity is Directory) {
        _copyDirectorySync(entity, Directory(newPath));
      }
    }
  }

  static Future<String> compressToZip(
    List<String> sourcePaths,
    String outputZipPath,
  ) async {
    return Isolate.run(() {
      final fsOut = PathResolver.toFsPath(outputZipPath);
      final encoder = ZipFileEncoder();
      encoder.create(fsOut);
      for (final rawSrc in sourcePaths) {
        final src = PathResolver.toFsPath(rawSrc);
        final type = FileSystemEntity.typeSync(src);
        if (type == FileSystemEntityType.file) {
          encoder.addFile(File(src), PathResolver.toCleanPath(p.basename(src)));
        } else if (type == FileSystemEntityType.directory) {
          encoder.addDirectory(Directory(src), includeDirName: true);
        }
      }
      encoder.close();
      return PathResolver.toCleanPath(fsOut);
    });
  }

  static Future<void> extractArchive(
    String archivePath,
    String destinationDir,
  ) async {
    await Isolate.run(() {
      final fsArchive = PathResolver.toFsPath(archivePath);
      final fsDest = PathResolver.toFsPath(destinationDir);
      final bytes = File(fsArchive).readAsBytesSync();
      final ext = p.extension(archivePath).toLowerCase();
      Archive archive;
      if (ext == '.zip') {
        archive = ZipDecoder().decodeBytes(bytes);
      } else if (ext == '.tar') {
        archive = TarDecoder().decodeBytes(bytes);
      } else if (ext == '.gz' || ext == '.tgz') {
        final gzBytes = GZipDecoder().decodeBytes(bytes);
        archive = TarDecoder().decodeBytes(gzBytes);
      } else {
        archive = ZipDecoder().decodeBytes(bytes);
      }
      final outDir = Directory(fsDest);
      if (!outDir.existsSync()) {
        outDir.createSync(recursive: true);
      }
      for (final file in archive) {
        final filePath = p.join(fsDest, file.name);
        if (file.isFile) {
          final outFile = File(filePath);
          outFile.parent.createSync(recursive: true);
          outFile.writeAsBytesSync(file.content as List<int>);
        } else {
          Directory(filePath).createSync(recursive: true);
        }
      }
    });
  }

  static Future<List<Map<String, dynamic>>> inspectArchive(
    String archivePath,
  ) async {
    return Isolate.run(() {
      final bytes = File(PathResolver.toFsPath(archivePath)).readAsBytesSync();
      final ext = p.extension(archivePath).toLowerCase();
      Archive archive;
      if (ext == '.tar') {
        archive = TarDecoder().decodeBytes(bytes);
      } else if (ext == '.gz' || ext == '.tgz') {
        final gzBytes = GZipDecoder().decodeBytes(bytes);
        archive = TarDecoder().decodeBytes(gzBytes);
      } else {
        archive = ZipDecoder().decodeBytes(bytes);
      }
      return archive
          .map((e) => {
                'name': e.name,
                'size': e.size,
                'isFile': e.isFile,
              })
          .toList();
    });
  }

  static Future<int> computeDirectorySize(String dirPath) async {
    return Isolate.run(() {
      int total = 0;
      void walk(Directory dir) {
        try {
          for (final entity in dir.listSync(followLinks: false)) {
            if (entity is File) {
              try {
                total += entity.lengthSync();
              } catch (_) {}
            } else if (entity is Directory) {
              walk(entity);
            }
          }
        } catch (_) {}
      }

      walk(Directory(PathResolver.toFsPath(dirPath)));
      return total;
    });
  }

  static Future<List<FileItem>> searchFiles(
    String rootPath,
    String query, {
    required bool showHidden,
    int maxResults = 250,
  }) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return [];
    return Isolate.run(() {
      final List<FileItem> results = [];
      void walk(Directory dir, int depth) {
        if (results.length >= maxResults || depth > 8) return;
        try {
          for (final entity in dir.listSync(followLinks: false)) {
            if (results.length >= maxResults) return;
            final cleanPath = PathResolver.toCleanPath(entity.path);
            final name = p.basename(cleanPath);
            if (!showHidden && name.startsWith('.')) continue;
            if (name.toLowerCase().contains(q)) {
              try {
                final stat = entity.statSync();
                final isDir = stat.type == FileSystemEntityType.directory;
                results.add(FileItem(
                  path: cleanPath,
                  name: name,
                  isDirectory: isDir,
                  size: isDir ? 0 : stat.size,
                  modified: stat.modified,
                  extension: isDir
                      ? ''
                      : p.extension(name).toLowerCase().replaceFirst('.', ''),
                ));
              } catch (_) {}
            }
            if (entity is Directory) {
              walk(entity, depth + 1);
            }
          }
        } catch (_) {}
      }

      walk(Directory(PathResolver.toFsPath(rootPath)), 0);
      return results;
    });
  }
}
