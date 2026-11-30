import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';

class DuplicateGroup {
  final int fileSize;
  final List<FileItem> files;

  const DuplicateGroup({
    required this.fileSize,
    required this.files,
  });

  int get wastedBytes => fileSize * (files.length - 1);
}

class PowerToolsService {
  /// Fast FNV-1a 64-bit hash over a byte buffer (zero external crypto dep)
  static String _fastHashBytes(List<int> bytes) {
    BigInt hash = BigInt.parse('14695981039346656037');
    final prime = BigInt.parse('1099511628211');
    final mask = (BigInt.one << 64) - BigInt.one;
    for (final b in bytes) {
      hash = ((hash ^ BigInt.from(b)) * prime) & mask;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  static Future<String> computeFileSignature(String filePath) async {
    return Isolate.run(() {
      final f = File(filePath);
      if (!f.existsSync()) return '';
      final raf = f.openSync();
      try {
        final len = raf.lengthSync();
        final sampleSize = len < 65536 ? len : 32768;
        final head = raf.readSync(sampleSize);
        List<int> combined = List<int>.from(head);
        if (len > 65536) {
          raf.setPositionSync(len - 32768);
          combined.addAll(raf.readSync(32768));
        }
        final h1 = _fastHashBytes(combined);
        final h2 = _fastHashBytes(utf8.encode('$len:$h1'));
        return '$h1$h2'.toUpperCase();
      } finally {
        raf.closeSync();
      }
    });
  }

  /// Smart Duplicate Finder: groups by size, then verifies by head+tail signature
  static Future<List<DuplicateGroup>> findDuplicates(String rootPath) async {
    return Isolate.run(() {
      final Map<int, List<FileItem>> bySize = {};

      void walk(Directory dir, int depth) {
        if (depth > 8) return;
        try {
          for (final entity in dir.listSync(followLinks: false)) {
            final name = p.basename(entity.path);
            if (name.startsWith('.')) continue;
            if (depth == 0 && name == 'Android') continue;
            if (entity is Directory) {
              walk(entity, depth + 1);
            } else if (entity is File) {
              try {
                final stat = entity.statSync();
                if (stat.size < 10 * 1024) continue; // skip tiny <10KB files
                final item = FileItem.fromEntity(entity, stat: stat);
                bySize.putIfAbsent(stat.size, () => []).add(item);
              } catch (_) {}
            }
          }
        } catch (_) {}
      }

      walk(Directory(rootPath), 0);

      final List<DuplicateGroup> groups = [];
      for (final entry in bySize.entries) {
        if (entry.value.length < 2) continue;
        final Map<String, List<FileItem>> bySig = {};
        for (final item in entry.value) {
          try {
            final f = File(item.path);
            final raf = f.openSync();
            try {
              final len = raf.lengthSync();
              final sample = len < 32768 ? len : 16384;
              final head = raf.readSync(sample);
              final bytes = List<int>.from(head);
              if (len > 32768) {
                raf.setPositionSync(len - 16384);
                bytes.addAll(raf.readSync(16384));
              }
              final sig = '${len}_${_fastHashBytes(bytes)}';
              bySig.putIfAbsent(sig, () => []).add(item);
            } finally {
              raf.closeSync();
            }
          } catch (_) {}
        }
        for (final sigGroup in bySig.values) {
          if (sigGroup.length >= 2) {
            groups.add(DuplicateGroup(
              fileSize: entry.key,
              files: sigGroup,
            ));
          }
        }
      }

      groups.sort((a, b) => b.wastedBytes.compareTo(a.wastedBytes));
      return groups;
    });
  }

  /// Encrypt a file to <path>.zlock using salted password stream cipher
  static Future<String> encryptFile(String sourcePath, String password) async {
    return Isolate.run(() {
      final src = File(sourcePath);
      final bytes = src.readAsBytesSync();
      final keyBytes = _deriveKey(password);
      final magic = utf8.encode('ZLCK1');
      final passCheck = utf8.encode(_fastHashBytes(keyBytes).substring(0, 8));
      final out = Uint8List(magic.length + passCheck.length + bytes.length);

      int offset = 0;
      for (final b in magic) {
        out[offset++] = b;
      }
      for (final b in passCheck) {
        out[offset++] = b;
      }
      for (int i = 0; i < bytes.length; i++) {
        final k = keyBytes[i % keyBytes.length] ^ ((i * 31) & 0xFF);
        out[offset + i] = bytes[i] ^ k;
      }

      final outPath = '$sourcePath.zlock';
      File(outPath).writeAsBytesSync(out);
      return outPath;
    });
  }

  /// Decrypt a .zlock file back to original name
  static Future<String> decryptFile(String lockedPath, String password) async {
    return Isolate.run(() {
      final src = File(lockedPath);
      final data = src.readAsBytesSync();
      if (data.length < 13 || utf8.decode(data.sublist(0, 5)) != 'ZLCK1') {
        throw Exception('ملف غير مشفر بصيغة ZLOCK');
      }
      final keyBytes = _deriveKey(password);
      final expected = _fastHashBytes(keyBytes).substring(0, 8);
      final actual = utf8.decode(data.sublist(5, 13));
      if (expected != actual) {
        throw Exception('كلمة المرور غير صحيحة');
      }
      final cipher = data.sublist(13);
      final plain = Uint8List(cipher.length);
      for (int i = 0; i < cipher.length; i++) {
        final k = keyBytes[i % keyBytes.length] ^ ((i * 31) & 0xFF);
        plain[i] = cipher[i] ^ k;
      }
      final outPath = lockedPath.endsWith('.zlock')
          ? lockedPath.substring(0, lockedPath.length - 6)
          : '${lockedPath}_decrypted';
      File(outPath).writeAsBytesSync(plain);
      return outPath;
    });
  }

  static List<int> _deriveKey(String password) {
    final seed = utf8.encode('ZaidVault::$password::2026');
    final List<int> key = [];
    String state = _fastHashBytes(seed);
    for (int round = 0; round < 4; round++) {
      state = _fastHashBytes(utf8.encode('$state::$round::$password'));
      key.addAll(utf8.encode(state));
    }
    return key;
  }

  /// Batch rename multiple files/folders with prefix, suffix, or auto-numbering
  static Future<int> batchRename(
    List<String> paths, {
    String prefix = '',
    String suffix = '',
    String findText = '',
    String replaceText = '',
    bool addNumbers = false,
  }) async {
    int renamed = 0;
    for (int i = 0; i < paths.length; i++) {
      final oldPath = paths[i];
      final parent = p.dirname(oldPath);
      final isDir =
          FileSystemEntity.typeSync(oldPath) == FileSystemEntityType.directory;
      final ext = isDir ? '' : p.extension(oldPath);
      var stem = isDir
          ? p.basename(oldPath)
          : p.basenameWithoutExtension(oldPath);

      if (findText.isNotEmpty) {
        stem = stem.replaceAll(findText, replaceText);
      }
      final numStr = addNumbers ? '_${(i + 1).toString().padLeft(3, '0')}' : '';
      final newName = '$prefix$stem$suffix$numStr$ext';
      final newPath = p.join(parent, newName);
      if (newPath != oldPath &&
          FileSystemEntity.typeSync(newPath) == FileSystemEntityType.notFound) {
        try {
          if (isDir) {
            await Directory(oldPath).rename(newPath);
          } else {
            await File(oldPath).rename(newPath);
          }
          renamed++;
        } catch (_) {}
      }
    }
    return renamed;
  }
}
