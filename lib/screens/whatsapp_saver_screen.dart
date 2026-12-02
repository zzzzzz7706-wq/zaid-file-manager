import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/native_channel.dart';
import '../widgets/file_icon_widget.dart';
import 'image_viewer_screen.dart';
import 'video_player_screen.dart';

class WhatsappSaverScreen extends StatefulWidget {
  final String rootPath;

  const WhatsappSaverScreen({super.key, required this.rootPath});

  @override
  State<WhatsappSaverScreen> createState() => _WhatsappSaverScreenState();
}

class _WhatsappSaverScreenState extends State<WhatsappSaverScreen> {
  List<FileItem> _images = [];
  List<FileItem> _videos = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _scanStatuses();
  }

  Future<void> _scanStatuses() async {
    setState(() => _loading = true);
    final root = widget.rootPath;
    final candidates = [
      p.join(root, 'Android', 'media', 'com.whatsapp', 'WhatsApp', 'Media', '.Statuses'),
      p.join(root, 'Android', 'media', 'com.whatsapp.w4b', 'WhatsApp Business', 'Media', '.Statuses'),
      p.join(root, 'WhatsApp', 'Media', '.Statuses'),
      p.join(root, 'WhatsApp Business', 'Media', '.Statuses'),
    ];

    final List<FileItem> imgs = [];
    final List<FileItem> vids = [];
    final seen = <String>{};

    for (final dirPath in candidates) {
      final dir = Directory(dirPath);
      if (!dir.existsSync()) continue;
      try {
        for (final entity in dir.listSync(followLinks: false)) {
          if (entity is! File) continue;
          final name = p.basename(entity.path);
          if (name == '.nomedia' || !seen.add(entity.path)) continue;
          final item = FileItem.fromEntity(entity);
          if (item.isImage) {
            imgs.add(item);
          } else if (item.isVideo) {
            vids.add(item);
          }
        }
      } catch (_) {}
    }

    imgs.sort((a, b) => b.modified.compareTo(a.modified));
    vids.sort((a, b) => b.modified.compareTo(a.modified));

    if (mounted) {
      setState(() {
        _images = imgs;
        _videos = vids;
        _loading = false;
      });
    }
  }

  Future<void> _saveStatus(FileItem item) async {
    try {
      final saveDir = Directory(p.join(widget.rootPath, 'Download', 'SavedStatuses'));
      if (!await saveDir.exists()) {
        await saveDir.create(recursive: true);
      }
      final dest = p.join(saveDir.path, item.name);
      await File(item.path).copy(dest);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حفظ الحالة في Download/SavedStatuses/${item.name}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر الحفظ: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('حالات واتساب والأعمال'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _scanStatuses,
            ),
          ],
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'صور (${_images.length})'),
              Tab(text: 'فيديو (${_videos.length})'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _buildGrid(_images, isVideo: false),
                  _buildGrid(_videos, isVideo: true),
                ],
              ),
      ),
    );
  }

  Widget _buildGrid(List<FileItem> items, {required bool isVideo}) {
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'لا توجد حالات معروضة مؤخراً في واتساب',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.82,
      ),
      itemCount: items.length,
      itemBuilder: (context, idx) {
        final item = items[idx];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              final paths = items.map((e) => e.path).toList();
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => isVideo
                      ? VideoPlayerScreen(videoPaths: paths, initialIndex: idx)
                      : ImageViewerScreen(imagePaths: paths, initialIndex: idx),
                ),
              );
            },
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: FileIconWidget(item: item, size: 88),
                  ),
                ),
                Container(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.10),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.download_rounded, size: 20),
                        tooltip: 'حفظ الحالة',
                        onPressed: () => _saveStatus(item),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.share_rounded, size: 19),
                        tooltip: 'مشاركة',
                        onPressed: () => NativeChannel.shareFiles([item.path]),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
