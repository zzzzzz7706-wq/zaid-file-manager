import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import '../models/recycle_item.dart';
import 'file_service.dart';

class RecycleService {
  static const String _binDirName = '.ZaidRecycleBin';
  static const String _indexFileName = 'index.json';

  static String binPath(String rootPath) => p.join(rootPath, _binDirName);

  static Future<Directory> _ensureBin(String rootPath) async {
    final dir = Directory(binPath(rootPath));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<List<RecycleItem>> listItems(String rootPath) async {
    final bin = await _ensureBin(rootPath);
    final indexFile = File(p.join(bin.path, _indexFileName));
    if (!await indexFile.exists()) return [];
    try {
      final raw = jsonDecode(await indexFile.readAsString()) as List<dynamic>;
      final items = raw
          .map((e) => RecycleItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((item) =>
              FileSystemEntity.typeSync(item.trashedPath) !=
              FileSystemEntityType.notFound)
          .toList();
      items.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
      return items;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveItems(
      String rootPath, List<RecycleItem> items) async {
    final bin = await _ensureBin(rootPath);
    final indexFile = File(p.join(bin.path, _indexFileName));
    await indexFile.writeAsString(
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  static Future<void> moveToRecycleBin(
    String rootPath,
    List<String> targetPaths,
  ) async {
    final bin = await _ensureBin(rootPath);
    final items = await listItems(rootPath);
    for (final srcPath in targetPaths) {
      final type = FileSystemEntity.typeSync(srcPath);
      if (type == FileSystemEntityType.notFound) continue;
      final isDir = type == FileSystemEntityType.directory;
      final name = p.basename(srcPath);
      final id = '${DateTime.now().microsecondsSinceEpoch}_${name.hashCode}';
      final trashedPath = p.join(bin.path, '${id}_$name');
      final size = isDir
          ? await FileService.computeDirectorySize(srcPath)
          : File(srcPath).lengthSync();

      try {
        if (isDir) {
          await Directory(srcPath).rename(trashedPath);
        } else {
          await File(srcPath).rename(trashedPath);
        }
      } catch (_) {
        await FileService.copyOrMove([srcPath], bin.path, isMove: true);
      }

      items.add(RecycleItem(
        id: id,
        originalPath: srcPath,
        trashedPath: trashedPath,
        name: name,
        isDirectory: isDir,
        size: size,
        deletedAt: DateTime.now(),
      ));
    }
    await _saveItems(rootPath, items);
  }

  static Future<void> restoreItem(String rootPath, RecycleItem item) async {
    final parent = Directory(p.dirname(item.originalPath));
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }
    String dest = item.originalPath;
    if (FileSystemEntity.typeSync(dest) != FileSystemEntityType.notFound) {
      final ext = p.extension(item.name);
      final stem = ext.isEmpty
          ? item.name
          : item.name.substring(0, item.name.length - ext.length);
      dest = p.join(parent.path, '${stem}_restored$ext');
    }

    if (item.isDirectory) {
      await Directory(item.trashedPath).rename(dest);
    } else {
      await File(item.trashedPath).rename(dest);
    }

    final items = await listItems(rootPath);
    items.removeWhere((e) => e.id == item.id);
    await _saveItems(rootPath, items);
  }

  static Future<void> deleteForever(String rootPath, RecycleItem item) async {
    await FileService.deletePermanently(item.trashedPath);
    final items = await listItems(rootPath);
    items.removeWhere((e) => e.id == item.id);
    await _saveItems(rootPath, items);
  }

  static Future<void> emptyBin(String rootPath) async {
    final items = await listItems(rootPath);
    for (final item in items) {
      await FileService.deletePermanently(item.trashedPath);
    }
    await _saveItems(rootPath, []);
  }
}
