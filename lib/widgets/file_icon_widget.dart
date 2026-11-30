import 'dart:io';
import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../theme/app_theme.dart';

class FileIconWidget extends StatelessWidget {
  final FileItem item;
  final double size;

  const FileIconWidget({
    super.key,
    required this.item,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    if (item.isDirectory) {
      return _buildFolderIcon();
    }
    if (item.isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image(
          image: ResizeImage(
            FileImage(File(item.path)),
            width: 160,
          ),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFileBadge(
            Icons.image_rounded,
            const Color(0xFFFFB300),
          ),
        ),
      );
    }
    if (item.isVideo) {
      return _buildFileBadge(Icons.play_circle_fill_rounded, const Color(0xFF9C27B0));
    }
    if (item.isAudio) {
      return _buildFileBadge(Icons.music_note_rounded, const Color(0xFFE91E63));
    }
    if (item.isApk) {
      return _buildFileBadge(Icons.android_rounded, const Color(0xFF00BFA5));
    }
    if (item.isArchive) {
      return _buildFileBadge(Icons.folder_zip_rounded, const Color(0xFF795548));
    }
    if (item.extension == 'pdf') {
      return _buildFileBadge(Icons.picture_as_pdf_rounded, const Color(0xFFE53935));
    }
    if (item.isTextEditable) {
      return _buildFileBadge(Icons.description_rounded, const Color(0xFF1E88E5));
    }
    if (item.isDocument) {
      return _buildFileBadge(Icons.article_rounded, const Color(0xFF2196F3));
    }
    return _buildFileBadge(Icons.insert_drive_file_rounded, const Color(0xFF607D8B));
  }

  Widget _buildFolderIcon() {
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
    } else if (lower == 'music' || lower == 'audio' || lower == 'ringtones' || lower == 'podcasts') {
      overlay = Icons.music_note_rounded;
    } else if (lower == 'documents') {
      overlay = Icons.description_rounded;
    } else if (lower == 'alarms' || lower == 'notifications') {
      overlay = Icons.notifications_rounded;
    } else if (lower == 'android') {
      overlay = Icons.android_rounded;
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(
            Icons.folder_rounded,
            size: size,
            color: item.isHidden
                ? AppTheme.esFolderBlue.withValues(alpha: 0.55)
                : AppTheme.esFolderBlue,
          ),
          if (overlay != null)
            Positioned(
              bottom: size * 0.22,
              child: Icon(
                overlay,
                size: size * 0.34,
                color: Colors.white.withValues(alpha: 0.9),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFileBadge(IconData icon, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(icon, color: color, size: size * 0.56),
          if (item.extension.isNotEmpty && size >= 40)
            Positioned(
              bottom: 3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  item.extension.length > 4
                      ? item.extension.substring(0, 4).toUpperCase()
                      : item.extension.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                    height: 1.1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
