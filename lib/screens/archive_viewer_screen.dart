import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/file_service.dart';

class ArchiveViewerScreen extends StatefulWidget {
  final String archivePath;

  const ArchiveViewerScreen({super.key, required this.archivePath});

  @override
  State<ArchiveViewerScreen> createState() => _ArchiveViewerScreenState();
}

class _ArchiveViewerScreenState extends State<ArchiveViewerScreen> {
  List<Map<String, dynamic>> _entries = [];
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
          _entries = list;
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

  Future<void> _extractHere() async {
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(p.basename(widget.archivePath)),
        actions: [
          if (!_loading && _error == null)
            TextButton.icon(
              onPressed: _extracting ? null : _extractHere,
              icon: const Icon(Icons.unarchive_rounded, color: Colors.white),
              label: const Text('فك الضغط', style: TextStyle(color: Colors.white)),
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
                    ListView.separated(
                      itemCount: _entries.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, idx) {
                        final e = _entries[idx];
                        final isFile = e['isFile'] as bool? ?? true;
                        final size = (e['size'] as num?)?.toInt() ?? 0;
                        return ListTile(
                          leading: Icon(
                            isFile
                                ? Icons.insert_drive_file_rounded
                                : Icons.folder_rounded,
                            color: isFile ? Colors.blueGrey : const Color(0xFF56A0FF),
                          ),
                          title: Text(
                            e['name'] as String? ?? '',
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          trailing: isFile
                              ? Text(
                                  FormatUtils.formatSize(size),
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.grey),
                                )
                              : null,
                        );
                      },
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
                                  Text('جاري فك الضغط...'),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
