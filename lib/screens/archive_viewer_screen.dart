import 'dart:io';
import 'dart:isolate';
import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/file_service.dart';
import '../services/native_channel.dart';
import '../services/path_resolver.dart';
import 'image_viewer_screen.dart';
import 'text_editor_screen.dart';

class _ArchiveNode {
  final String name;
  final String fullPath;
  final bool isDir;
  final int size;

  const _ArchiveNode({
    required this.name,
    required this.fullPath,
    required this.isDir,
    required this.size,
  });
}

class ArchiveViewerScreen extends StatefulWidget {
  final String archivePath;

  const ArchiveViewerScreen({super.key, required this.archivePath});

  @override
  State<ArchiveViewerScreen> createState() => _ArchiveViewerScreenState();
}

class _ArchiveViewerScreenState extends State<ArchiveViewerScreen> {
  List<Map<String, dynamic>> _allEntries = [];
  String _currentPrefix = '';
  bool _loading = true;
  bool _extracting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await FileService.inspectArchive(widget.archivePath);
      if (mounted) {
        setState(() {
          _allEntries = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'تعذرت قراءة الأرشيف: $e';
          _loading = false;
        });
      }
    }
  }

  List<_ArchiveNode> get _currentChildren {
    final Map<String, _ArchiveNode> folders = {};
    final List<_ArchiveNode> files = [];

    for (final entry in _allEntries) {
      var rawName = (entry['name'] as String? ?? '').replaceAll('\\', '/');
      if (rawName.startsWith('/')) rawName = rawName.substring(1);
      if (!rawName.startsWith(_currentPrefix)) continue;

      final rest = rawName.substring(_currentPrefix.length);
      if (rest.isEmpty) continue;

      final slashIdx = rest.indexOf('/');
      if (slashIdx != -1) {
        final dirName = rest.substring(0, slashIdx);
        final dirFull = '$_currentPrefix$dirName/';
        folders.putIfAbsent(
          dirFull,
          () => _ArchiveNode(
            name: dirName,
            fullPath: dirFull,
            isDir: true,
            size: 0,
          ),
        );
      } else {
        final isFile = entry['isFile'] as bool? ?? true;
        if (isFile) {
          files.add(_ArchiveNode(
            name: rest,
            fullPath: rawName,
            isDir: false,
            size: (entry['size'] as num?)?.toInt() ?? 0,
          ));
        }
      }
    }

    final folderList = folders.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    files.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return [...folderList, ...files];
  }

  Future<String?> _extractSingleEntryToCache(String entryFullPath) async {
    final archivePath = widget.archivePath;
    final tempDir = Directory.systemTemp.createTempSync('zaid_zip_');
    return Isolate.run(() {
      final bytes = File(PathResolver.toFsPath(archivePath)).readAsBytesSync();
      final ext = p.extension(archivePath).toLowerCase();
      Archive archive;
      if (ext == '.tar') {
        archive = TarDecoder().decodeBytes(bytes);
      } else if (ext == '.gz' || ext == '.tgz') {
        archive = TarDecoder().decodeBytes(GZipDecoder().decodeBytes(bytes));
      } else {
        archive = ZipDecoder().decodeBytes(bytes);
      }
      for (final file in archive) {
        final norm = file.name.replaceAll('\\', '/');
        if (norm == entryFullPath && file.isFile) {
          final outPath = p.join(tempDir.path, p.basename(entryFullPath));
          File(outPath).writeAsBytesSync(file.content as List<int>);
          return outPath;
        }
      }
      return null;
    });
  }

  Future<void> _previewEntry(_ArchiveNode node) async {
    setState(() => _extracting = true);
    try {
      final extracted = await _extractSingleEntryToCache(node.fullPath);
      if (!mounted) return;
      setState(() => _extracting = false);
      if (extracted == null) return;

      final ext = p.extension(extracted).toLowerCase().replaceFirst('.', '');
      if (FileItem.imageExtensions.contains(ext)) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ImageViewerScreen(imagePaths: [extracted], initialIndex: 0),
          ),
        );
      } else if (FileItem.textExtensions.contains(ext)) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TextEditorScreen(
              filePath: extracted,
              defaultDirectory: p.dirname(widget.archivePath),
            ),
          ),
        );
      } else {
        await NativeChannel.openFile(extracted);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _extracting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر فتح الملف: $e')),
        );
      }
    }
  }

  Future<void> _extractAllHere() async {
    final folderName = p.basenameWithoutExtension(widget.archivePath);
    final dest = p.join(p.dirname(widget.archivePath), folderName);
    setState(() => _extracting = true);
    try {
      await FileService.extractArchive(widget.archivePath, dest);
      if (mounted) {
        setState(() => _extracting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم فك الضغط بنجاح إلى: $folderName')),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _extracting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('فشل فك الضغط: $e')),
        );
      }
    }
  }

  void _goUp() {
    if (_currentPrefix.isEmpty) return;
    final trimmed = _currentPrefix.substring(0, _currentPrefix.length - 1);
    final lastSlash = trimmed.lastIndexOf('/');
    setState(() {
      _currentPrefix = lastSlash == -1 ? '' : trimmed.substring(0, lastSlash + 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final children = _currentChildren;
    final segments =
        _currentPrefix.split('/').where((s) => s.isNotEmpty).toList();

    return PopScope(
      canPop: _currentPrefix.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _currentPrefix.isNotEmpty) {
          _goUp();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(p.basename(widget.archivePath)),
          actions: [
            if (!_loading && _error == null)
              TextButton.icon(
                onPressed: _extracting ? null : _extractAllHere,
                icon: const Icon(Icons.unarchive_rounded, color: Colors.white),
                label: const Text('فك الضغط الكل',
                    style: TextStyle(color: Colors.white)),
              ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
                  )
                : Stack(
                    children: [
                      Column(
                        children: [
                          // Breadcrumb inside archive
                          Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              border: Border(
                                bottom: BorderSide(
                                    color: Colors.grey.withValues(alpha: 0.2)),
                              ),
                            ),
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  InkWell(
                                    onTap: () =>
                                        setState(() => _currentPrefix = ''),
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4),
                                        child: Text(
                                          p.basename(widget.archivePath),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: _currentPrefix.isEmpty
                                                ? Theme.of(context)
                                                    .colorScheme
                                                    .primary
                                                : Colors.grey,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  for (int i = 0; i < segments.length; i++) ...[
                                    const Center(
                                      child: Icon(Icons.chevron_right_rounded,
                                          size: 16, color: Colors.grey),
                                    ),
                                    InkWell(
                                      onTap: () {
                                        final prefix =
                                            '${segments.sublist(0, i + 1).join('/')}/';
                                        setState(() => _currentPrefix = prefix);
                                      },
                                      child: Center(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 4),
                                          child: Text(
                                            segments[i],
                                            style: TextStyle(
                                              fontWeight:
                                                  i == segments.length - 1
                                                      ? FontWeight.bold
                                                      : FontWeight.normal,
                                              color: i == segments.length - 1
                                                  ? Theme.of(context)
                                                      .colorScheme
                                                      .primary
                                                  : Colors.grey,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: children.isEmpty
                                ? const Center(
                                    child: Text('المجلد فارغ داخل الأرشيف',
                                        style: TextStyle(color: Colors.grey)))
                                : ListView.separated(
                                    itemCount: children.length,
                                    separatorBuilder: (_, __) =>
                                        const Divider(height: 1),
                                    itemBuilder: (context, idx) {
                                      final node = children[idx];
                                      return ListTile(
                                        leading: Icon(
                                          node.isDir
                                              ? Icons.folder_rounded
                                              : Icons.insert_drive_file_rounded,
                                          size: 36,
                                          color: node.isDir
                                              ? const Color(0xFF4C9AFF)
                                              : Colors.blueGrey,
                                        ),
                                        title: Text(
                                          node.name,
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600),
                                        ),
                                        subtitle: node.isDir
                                            ? const Text('مجلد مضغوط',
                                                style: TextStyle(fontSize: 11.5))
                                            : Text(
                                                FormatUtils.formatSize(node.size),
                                                style: const TextStyle(
                                                    fontSize: 11.5),
                                              ),
                                        trailing: node.isDir
                                            ? const Icon(
                                                Icons.chevron_right_rounded,
                                                color: Colors.grey)
                                            : const Icon(
                                                Icons.visibility_outlined,
                                                size: 20,
                                                color: Colors.grey),
                                        onTap: () {
                                          if (node.isDir) {
                                            setState(() =>
                                                _currentPrefix = node.fullPath);
                                          } else {
                                            _previewEntry(node);
                                          }
                                        },
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                      if (_extracting)
                        Container(
                          color: Colors.black45,
                          child: const Center(
                            child: Card(
                              child: Padding(
                                padding: EdgeInsets.all(20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircularProgressIndicator(),
                                    SizedBox(height: 12),
                                    Text('جاري معالجة الأرشيف...'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }
}
