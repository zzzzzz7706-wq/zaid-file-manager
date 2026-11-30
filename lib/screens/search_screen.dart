import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/file_service.dart';
import '../services/native_channel.dart';
import '../state/file_manager_controller.dart';
import '../widgets/file_icon_widget.dart';
import 'archive_viewer_screen.dart';
import 'image_viewer_screen.dart';
import 'music_player_screen.dart';
import 'text_editor_screen.dart';
import 'video_player_screen.dart';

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
  final TextEditingController _queryCtrl = TextEditingController();
  List<FileItem> _results = [];
  bool _searching = false;
  String _typeFilter = 'all';

  Future<void> _runSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _results = []);
      return;
    }
    setState(() => _searching = true);
    final res = await FileService.searchFiles(
      widget.searchRoot,
      query,
      showHidden: widget.controller.showHiddenFiles,
    );
    if (mounted) {
      setState(() {
        _results = res;
        _searching = false;
      });
    }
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
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredResults;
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
          onSubmitted: _runSearch,
          onChanged: (v) {
            if (v.length >= 2) _runSearch(v);
          },
        ),
        actions: [
          if (_queryCtrl.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                _queryCtrl.clear();
                setState(() => _results = []);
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
          const Divider(height: 1),
          Expanded(
            child: _searching
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? Center(
                        child: Text(
                          _queryCtrl.text.isEmpty
                              ? 'اكتب اسم الملف للبحث السريع'
                              : 'لا توجد نتائج مطابقة',
                          style: const TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, idx) {
                          final item = items[idx];
                          return ListTile(
                            leading: FileIconWidget(item: item, size: 40),
                            title: Text(item.name,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                              item.path,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                            onTap: () async {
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
                                    builder: (_) => ArchiveViewerScreen(
                                        archivePath: item.path),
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
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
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
