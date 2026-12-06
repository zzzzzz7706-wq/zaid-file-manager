import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/native_channel.dart';
import '../services/path_resolver.dart';
import '../state/file_manager_controller.dart';
import '../widgets/file_icon_widget.dart';
import 'archive_viewer_screen.dart';
import 'image_viewer_screen.dart';
import 'music_player_screen.dart';
import 'text_editor_screen.dart';
import 'video_player_screen.dart';

class _SearchIsolateArgs {
  final SendPort sendPort;
  final String rootPath;
  final String query;
  final bool showHidden;
  final int maxResults;

  const _SearchIsolateArgs({
    required this.sendPort,
    required this.rootPath,
    required this.query,
    required this.showHidden,
    this.maxResults = 500,
  });
}

class SearchScreen extends StatefulWidget {
  final FileManagerController controller;
  final String searchRoot;

  const SearchScreen({
    super.key,
    required this.controller,
    required this.searchRoot,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const Set<String> _ignoredCacheDirs = {
    '.thumbnails',
    'thumbnails',
    'cache',
    '.cache',
    'code_cache',
    'gpucache',
    'shadercache',
    '.trash',
    '.zaidrecyclebin',
  };

  final TextEditingController _queryCtrl = TextEditingController();
  final List<FileItem> _results = [];

  Timer? _debounceTimer;
  Isolate? _searchIsolate;
  ReceivePort? _receivePort;

  bool _searching = false;
  bool _stoppedManually = false;
  String _typeFilter = 'all';

  void _onQueryChanged(String value) {
    _debounceTimer?.cancel();
    _killRunningSearch();

    if (value.trim().isEmpty) {
      setState(() {
        _results.clear();
        _searching = false;
        _stoppedManually = false;
      });
      return;
    }

    setState(() {
      _stoppedManually = false;
    });

    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        _startSearch(value);
      }
    });
  }

  void _killRunningSearch() {
    _receivePort?.close();
    _receivePort = null;
    _searchIsolate?.kill(priority: Isolate.immediate);
    _searchIsolate = null;
  }

  void _stopSearchManually() {
    _debounceTimer?.cancel();
    _killRunningSearch();
    if (mounted) {
      setState(() {
        _searching = false;
        _stoppedManually = true;
      });
    }
  }

  Future<void> _startSearch(String rawQuery) async {
    _debounceTimer?.cancel();
    _killRunningSearch();

    final q = rawQuery.trim();
    if (q.isEmpty) {
      setState(() {
        _results.clear();
        _searching = false;
        _stoppedManually = false;
      });
      return;
    }

    final port = ReceivePort();
    _receivePort = port;

    setState(() {
      _results.clear();
      _searching = true;
      _stoppedManually = false;
    });

    port.listen((msg) {
      if (!mounted || _receivePort != port) return;
      if (msg is List<FileItem>) {
        setState(() {
          _results.addAll(msg);
        });
      } else if (msg == null) {
        _killRunningSearch();
        setState(() {
          _searching = false;
        });
      }
    });

    try {
      _searchIsolate = await Isolate.spawn(
        _searchIsolateEntry,
        _SearchIsolateArgs(
          sendPort: port.sendPort,
          rootPath: widget.searchRoot,
          query: q,
          showHidden: widget.controller.showHiddenFiles,
        ),
      );
    } catch (_) {
      _killRunningSearch();
      if (mounted) {
        setState(() => _searching = false);
      }
    }
  }

  static void _searchIsolateEntry(_SearchIsolateArgs args) {
    final needle = args.query.toLowerCase();
    final cleanRoot = PathResolver.toCleanPath(args.rootPath);
    final rootLower = p.basename(cleanRoot).toLowerCase();
    final skipCacheDirs = !_ignoredCacheDirs.contains(rootLower);

    final queue = Queue<String>()..add(cleanRoot);
    List<FileItem> pendingBatch = [];
    int totalFound = 0;
    int lastFlushMs = DateTime.now().millisecondsSinceEpoch;

    void flushBatch({bool force = false}) {
      if (pendingBatch.isEmpty) return;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      if (force || totalFound <= 8 || nowMs - lastFlushMs >= 45) {
        args.sendPort.send(pendingBatch);
        pendingBatch = [];
        lastFlushMs = nowMs;
      }
    }

    while (queue.isNotEmpty && totalFound < args.maxResults) {
      final currentCleanDir = queue.removeFirst();
      final fsDirPath = PathResolver.toFsPath(currentCleanDir);

      List<FileSystemEntity> entries;
      try {
        entries = Directory(fsDirPath).listSync(followLinks: false);
      } catch (_) {
        continue;
      }

      for (final entity in entries) {
        if (totalFound >= args.maxResults) break;

        final rawName = p.basename(entity.path);
        final cleanName = PathResolver.toCleanPath(rawName);
        if (cleanName.isEmpty) continue;

        final lowerName = cleanName.toLowerCase();
        if (!args.showHidden && cleanName.startsWith('.')) continue;

        final isDir = entity is Directory;
        if (isDir && skipCacheDirs && _ignoredCacheDirs.contains(lowerName)) {
          continue;
        }

        final childCleanPath = '$currentCleanDir/$cleanName';

        if (lowerName.contains(needle)) {
          try {
            final stat = entity.statSync();
            final ext = isDir
                ? ''
                : p.extension(cleanName).toLowerCase().replaceFirst('.', '');
            pendingBatch.add(
              FileItem(
                path: childCleanPath,
                name: cleanName,
                isDirectory: isDir,
                size: isDir ? 0 : stat.size,
                modified: stat.modified,
                extension: ext,
              ),
            );
            totalFound++;
            flushBatch();
          } catch (_) {}
        }

        if (isDir) {
          queue.add(childCleanPath);
        }
      }
    }

    flushBatch(force: true);
    args.sendPort.send(null);
  }

  List<FileItem> get _filteredResults {
    switch (_typeFilter) {
      case 'dir':
        return _results.where((e) => e.isDirectory).toList();
      case 'image':
        return _results.where((e) => e.isImage).toList();
      case 'video':
        return _results.where((e) => e.isVideo).toList();
      case 'doc':
        return _results.where((e) => e.isDocument).toList();
      case 'apk':
        return _results.where((e) => e.isApk).toList();
      default:
        return _results;
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _killRunningSearch();
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredResults;
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _queryCtrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          cursorColor: Colors.white,
          decoration: const InputDecoration(
            hintText: 'ابحث عن ملف أو مجلد...',
            hintStyle: TextStyle(color: Colors.white70),
            border: InputBorder.none,
          ),
          textInputAction: TextInputAction.search,
          onSubmitted: _startSearch,
          onChanged: _onQueryChanged,
        ),
        actions: [
          if (_searching)
            IconButton(
              icon: const Icon(Icons.stop_circle_outlined),
              tooltip: 'إيقاف البحث',
              onPressed: _stopSearchManually,
            ),
          if (_queryCtrl.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: 'مسح',
              onPressed: () {
                _debounceTimer?.cancel();
                _killRunningSearch();
                _queryCtrl.clear();
                setState(() {
                  _results.clear();
                  _searching = false;
                  _stoppedManually = false;
                });
              },
            ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                _chip('الكل', 'all'),
                _chip('مجلدات', 'dir'),
                _chip('صور', 'image'),
                _chip('فيديو', 'video'),
                _chip('مستندات', 'doc'),
                _chip('APK', 'apk'),
              ],
            ),
          ),
          if (_searching || (_stoppedManually && _results.isNotEmpty))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: primary.withValues(alpha: 0.08),
              child: Row(
                children: [
                  if (_searching) ...[
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ] else ...[
                    Icon(Icons.pause_circle_outline_rounded,
                        size: 16, color: primary),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      _searching
                          ? 'جاري البحث... تم العثور على ${items.length} نتيجة'
                          : 'تم إيقاف البحث (${items.length} نتيجة)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: primary,
                      ),
                    ),
                  ),
                  if (_searching)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: Colors.redAccent,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _stopSearchManually,
                      icon: const Icon(Icons.stop_rounded, size: 18),
                      label: const Text(
                        'إيقاف',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),
          if (_searching) const LinearProgressIndicator(minHeight: 2),
          const Divider(height: 1),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      _queryCtrl.text.trim().isEmpty
                          ? 'اكتب اسم الملف للبحث السريع'
                          : _searching
                              ? 'جاري فحص المجلدات...'
                              : 'لا توجد نتائج مطابقة',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final item = items[idx];
                      final displayName =
                          FormatUtils.toEnglishDigits(item.name);
                      final nameDir = FormatUtils.hasArabic(displayName)
                          ? TextDirection.rtl
                          : TextDirection.ltr;
                      return ListTile(
                        leading: FileIconWidget(item: item, size: 40),
                        title: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: nameDir,
                          ),
                        ),
                        subtitle: Text(
                          item.path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 11),
                        ),
                        onTap: () => _openItem(item),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _openItem(FileItem item) async {
    if (item.isDirectory) {
      Navigator.pop(context);
      await widget.controller.openLocalPath(item.path);
    } else if (item.isImage) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ImageViewerScreen(
            imagePaths: [item.path],
            initialIndex: 0,
          ),
        ),
      );
    } else if (item.isAudio) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MusicPlayerScreen(
            audioPaths: [item.path],
            initialIndex: 0,
          ),
        ),
      );
    } else if (item.isVideo) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoPlayerScreen(
            videoPaths: [item.path],
            initialIndex: 0,
          ),
        ),
      );
    } else if (item.isArchive) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ArchiveViewerScreen(archivePath: item.path),
        ),
      );
    } else if (item.isTextEditable) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TextEditorScreen(
            filePath: item.path,
            defaultDirectory: p.dirname(item.path),
          ),
        ),
      );
    } else {
      await NativeChannel.openFile(item.path);
    }
  }

  Widget _chip(String label, String key) {
    final selected = _typeFilter == key;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _typeFilter = key),
      ),
    );
  }
}
