import 'dart:io';
import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../services/native_channel.dart';
import '../theme/app_theme.dart';

class FileIconWidget extends StatefulWidget {
  final FileItem item;
  final double size;
  final Color? folderColor;

  const FileIconWidget({
    super.key,
    required this.item,
    this.size = 64,
    this.folderColor,
  });

  @override
  State<FileIconWidget> createState() => _FileIconWidgetState();
}

class _FileIconWidgetState extends State<FileIconWidget> {
  String? _thumbPath;

  @override
  void initState() {
    super.initState();
    _loadNativePreview();
  }

  @override
  void didUpdateWidget(covariant FileIconWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.path != widget.item.path) {
      _thumbPath = null;
      _loadNativePreview();
    }
  }

  void _loadNativePreview() {
    final item = widget.item;
    if (item.isDirectory) return;
    if (!item.isVideo && !item.isApk) return;

    final cached = NativeChannel.getCachedThumb(item.path);
    if (cached != null) {
      _thumbPath = cached;
      return;
    }

    final future = item.isVideo
        ? NativeChannel.getVideoThumbnail(item.path)
        : NativeChannel.getApkIcon(item.path);

    future.then((path) {
      if (mounted && path != null && path.isNotEmpty) {
        setState(() => _thumbPath = path);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final size = widget.size;

    if (item.isDirectory) {
      return _buildFolderIcon(item, size);
    }

    // Crisp Image Thumbnail
    if (item.isImage) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.black.withValues(alpha: 0.08), width: 0.8),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: Image(
            image: ResizeImage(
              FileImage(File(item.path)),
              width: 180,
            ),
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _buildDocBadge(
              Icons.image_rounded,
              const Color(0xFFFFA000),
              'IMG',
              size,
            ),
          ),
        ),
      );
    }

    // Real Video Thumbnail with crisp play icon overlay
    if (item.isVideo) {
      if (_thumbPath != null && File(_thumbPath!).existsSync()) {
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.black.withValues(alpha: 0.12), width: 0.8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(
                  File(_thumbPath!),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _buildDocBadge(
                    Icons.play_arrow_rounded,
                    const Color(0xFF8E24AA),
                    'VID',
                    size,
                  ),
                ),
                Center(
                  child: Container(
                    width: size * 0.42,
                    height: size * 0.42,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.58),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: size * 0.28,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return _buildDocBadge(
        Icons.play_circle_fill_rounded,
        const Color(0xFF8E24AA),
        item.extension.toUpperCase(),
        size,
      );
    }

    // Real APK App Icon
    if (item.isApk) {
      if (_thumbPath != null && File(_thumbPath!).existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.file(
            File(_thumbPath!),
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => _buildDocBadge(
              Icons.android_rounded,
              const Color(0xFF00BFA5),
              'APK',
              size,
            ),
          ),
        );
      }
      return _buildDocBadge(
        Icons.android_rounded,
        const Color(0xFF00BFA5),
        'APK',
        size,
      );
    }

    // Bold ES-style PDF icon (vivid red document sheet like frame 00:00!)
    if (item.extension == 'pdf') {
      return _buildSolidDocSheet(
        color: const Color(0xFFEF5350),
        icon: Icons.picture_as_pdf_rounded,
        label: 'PDF',
        size: size,
      );
    }

    if (item.extension == 'html' || item.extension == 'htm') {
      return _buildSolidDocSheet(
        color: const Color(0xFF42A5F5),
        icon: Icons.public_rounded,
        label: 'HTML',
        size: size,
      );
    }

    if (item.extension == 'doc' || item.extension == 'docx') {
      return _buildSolidDocSheet(
        color: const Color(0xFF1976D2),
        icon: Icons.description_rounded,
        label: 'DOC',
        size: size,
      );
    }

    if (item.extension == 'xls' || item.extension == 'xlsx' || item.extension == 'csv') {
      return _buildSolidDocSheet(
        color: const Color(0xFF2E7D32),
        icon: Icons.table_chart_rounded,
        label: 'XLS',
        size: size,
      );
    }

    if (item.isAudio) {
      return _buildSolidDocSheet(
        color: const Color(0xFFE91E63),
        icon: Icons.music_note_rounded,
        label: item.extension.isEmpty ? 'MP3' : item.extension.toUpperCase(),
        size: size,
      );
    }

    if (item.isArchive) {
      return _buildSolidDocSheet(
        color: const Color(0xFF795548),
        icon: Icons.folder_zip_rounded,
        label: item.extension.isEmpty ? 'ZIP' : item.extension.toUpperCase(),
        size: size,
      );
    }

    if (item.isTextEditable) {
      return _buildSolidDocSheet(
        color: const Color(0xFF1E88E5),
        icon: Icons.code_rounded,
        label: item.extension.isEmpty ? 'TXT' : item.extension.toUpperCase(),
        size: size,
      );
    }

    return _buildDocBadge(
      Icons.insert_drive_file_rounded,
      const Color(0xFF607D8B),
      item.extension.isEmpty ? 'FILE' : item.extension.toUpperCase(),
      size,
    );
  }

  Widget _buildFolderIcon(FileItem item, double size) {
    final lower = item.name.toLowerCase();
    IconData? overlay;
    if (lower == 'download' || lower == 'downloads') {
      overlay = Icons.arrow_downward_rounded;
    } else if (lower == 'dcim' || lower == 'camera') {
      overlay = Icons.camera_alt_rounded;
    } else if (lower == 'pictures' || lower == 'screenshots') {
      overlay = Icons.photo_rounded;
    } else if (lower == 'movies' || lower == 'video' || lower == 'videos') {
      overlay = Icons.movie_rounded;
    } else if (lower == 'music' ||
        lower == 'audio' ||
        lower == 'ringtones' ||
        lower == 'podcasts') {
      overlay = Icons.music_note_rounded;
    } else if (lower == 'documents') {
      overlay = Icons.description_rounded;
    } else if (lower == 'alarms' || lower == 'notifications') {
      overlay = Icons.notifications_rounded;
    } else if (lower == 'android') {
      overlay = Icons.android_rounded;
    } else if (lower == 'fonts' || lower == 'خطوط') {
      overlay = Icons.font_download_rounded;
    }

    final baseColor = widget.folderColor ?? AppTheme.esFolderBlue;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.folder_rounded,
            size: size * 1.12,
            color: item.isHidden
                ? baseColor.withValues(alpha: 0.45)
                : baseColor,
          ),
          if (overlay != null)
            Positioned(
              bottom: size * 0.20,
              child: Icon(
                overlay,
                size: size * 0.36,
                color: Colors.white,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSolidDocSheet({
    required Color color,
    required IconData icon,
    required String label,
    required double size,
  }) {
    final shortLabel = label.length > 4 ? label.substring(0, 4) : label;
    return Container(
      width: size * 0.88,
      height: size * 0.96,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(9),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.24),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: size * 0.44),
          if (size >= 34) ...[
            const SizedBox(height: 2),
            Text(
              shortLabel,
              style: TextStyle(
                color: Colors.white,
                fontSize: (size * 0.17).clamp(7.5, 11.0),
                fontWeight: FontWeight.bold,
                height: 1.0,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDocBadge(IconData icon, Color color, String label, double size) {
    final shortLabel = label.length > 4 ? label.substring(0, 4) : label;
    return Container(
      width: size * 0.9,
      height: size * 0.94,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.9),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: size * 0.46),
          if (shortLabel.isNotEmpty && size >= 34) ...[
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                shortLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
