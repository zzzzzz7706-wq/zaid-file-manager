import 'dart:io';
import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../services/native_channel.dart';
import '../services/path_resolver.dart';
import '../theme/app_theme.dart';

class LazyAppIcon extends StatefulWidget {
  final String packageName;
  final double size;
  final double borderRadius;

  const LazyAppIcon({
    super.key,
    required this.packageName,
    this.size = 42,
    this.borderRadius = 10,
  });

  @override
  State<LazyAppIcon> createState() => _LazyAppIconState();
}

class _LazyAppIconState extends State<LazyAppIcon> {
  String? _iconPath;

  @override
  void initState() {
    super.initState();
    _loadIcon();
  }

  @override
  void didUpdateWidget(covariant LazyAppIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.packageName != widget.packageName) {
      _iconPath = null;
      _loadIcon();
    }
  }

  void _loadIcon() {
    final pkg = widget.packageName;
    if (pkg.isEmpty) return;
    final cached = NativeChannel.getCachedPackageIcon(pkg);
    if (cached != null) {
      _iconPath = cached;
      return;
    }
    NativeChannel.getPackageIcon(pkg).then((path) {
      if (mounted && path != null && path.isNotEmpty) {
        setState(() => _iconPath = path);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_iconPath != null && File(_iconPath!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: Image.file(
          File(_iconPath!),
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback(),
        ),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: const Color(0xFF00BFA5).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(widget.borderRadius),
      ),
      child: Icon(
        Icons.android_rounded,
        color: const Color(0xFF00BFA5),
        size: widget.size * 0.58,
      ),
    );
  }
}

class FileIconWidget extends StatefulWidget {
  final FileItem item;
  final double size;
  final Color? folderColor;

  const FileIconWidget({
    super.key,
    required this.item,
    this.size = 62,
    this.folderColor,
  });

  @override
  State<FileIconWidget> createState() => _FileIconWidgetState();
}

class _FileIconWidgetState extends State<FileIconWidget> {
  String? _thumbPath;
  String? _folderAppIconPath;

  @override
  void initState() {
    super.initState();
    if (widget.item.isDirectory) {
      NativeChannel.folderLinksVersion.addListener(_onFolderLinksChanged);
    }
    _loadNativePreview();
  }

  @override
  void didUpdateWidget(covariant FileIconWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.isDirectory != widget.item.isDirectory) {
      if (oldWidget.item.isDirectory) {
        NativeChannel.folderLinksVersion.removeListener(_onFolderLinksChanged);
      }
      if (widget.item.isDirectory) {
        NativeChannel.folderLinksVersion.addListener(_onFolderLinksChanged);
      }
    }
    if (oldWidget.item.path != widget.item.path) {
      _thumbPath = null;
      _folderAppIconPath = null;
      _loadNativePreview();
    }
  }

  @override
  void dispose() {
    if (widget.item.isDirectory) {
      NativeChannel.folderLinksVersion.removeListener(_onFolderLinksChanged);
    }
    super.dispose();
  }

  void _onFolderLinksChanged() {
    if (!mounted || !widget.item.isDirectory) return;
    _folderAppIconPath = null;
    _loadNativePreview();
    setState(() {});
  }

  void _loadNativePreview() {
    final item = widget.item;
    if (item.isDirectory) {
      final linkedPkg = NativeChannel.getFolderAppLink(item.path);
      if (linkedPkg == NativeChannel.noAppSentinel) {
        _folderAppIconPath = null;
        return;
      }
      if (linkedPkg != null && linkedPkg.isNotEmpty) {
        final cachedCustom = NativeChannel.getCachedPackageIcon(linkedPkg);
        if (cachedCustom != null) {
          _folderAppIconPath = cachedCustom;
          return;
        }
        NativeChannel.getPackageIcon(linkedPkg).then((path) {
          if (mounted &&
              NativeChannel.getFolderAppLink(item.path) == linkedPkg &&
              path != null &&
              path.isNotEmpty) {
            setState(() => _folderAppIconPath = path);
          }
        });
        return;
      }

      final cachedApp = NativeChannel.getCachedFolderAppIcon(item.name);
      if (cachedApp != null) {
        _folderAppIconPath = cachedApp;
        return;
      }
      NativeChannel.getFolderAppIcon(item.name).then((path) {
        if (mounted &&
            NativeChannel.getFolderAppLink(item.path) == null &&
            path != null &&
            path.isNotEmpty) {
          setState(() => _folderAppIconPath = path);
        }
      });
      return;
    }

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
    // STRICT uniform bounding box so EVERY file & folder aligns identically!
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Center(child: _buildInner()),
    );
  }

  Widget _buildInner() {
    final item = widget.item;
    final size = widget.size;

    if (item.isDirectory) {
      return _buildFolderIcon(item, size);
    }

    // Encrypted .zlock vault file
    if (item.extension == 'zlock') {
      return _buildUniformSheet(
        color: const Color(0xFF455A64),
        icon: Icons.lock_rounded,
        label: 'LOCK',
        size: size,
      );
    }

    // Crisp Image Thumbnail (strict uniform size)
    if (item.isImage) {
      return Container(
        width: size * 0.92,
        height: size * 0.92,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: Colors.black.withValues(alpha: 0.10), width: 0.8),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Image(
            image: ResizeImage(
              FileImage(File(PathResolver.toFsPath(item.path))),
              width: 180,
            ),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _buildUniformSheet(
              color: const Color(0xFFFFA000),
              icon: Icons.image_rounded,
              label: 'IMG',
              size: size,
            ),
          ),
        ),
      );
    }

    // Real Video Thumbnail with crisp play icon overlay
    if (item.isVideo) {
      if (_thumbPath != null && File(_thumbPath!).existsSync()) {
        return Container(
          width: size * 0.92,
          height: size * 0.92,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: Colors.black.withValues(alpha: 0.14), width: 0.8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(
                  File(_thumbPath!),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _buildUniformSheet(
                    color: const Color(0xFF8E24AA),
                    icon: Icons.play_arrow_rounded,
                    label: 'VID',
                    size: size,
                  ),
                ),
                Center(
                  child: Container(
                    width: size * 0.40,
                    height: size * 0.40,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: size * 0.26,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return _buildUniformSheet(
        color: const Color(0xFF8E24AA),
        icon: Icons.play_circle_fill_rounded,
        label: item.extension.isEmpty ? 'VID' : item.extension.toUpperCase(),
        size: size,
      );
    }

    // Real APK App Icon (strict uniform size)
    if (item.isApk) {
      if (_thumbPath != null && File(_thumbPath!).existsSync()) {
        return SizedBox(
          width: size * 0.90,
          height: size * 0.90,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(_thumbPath!),
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => _buildUniformSheet(
                color: const Color(0xFF00BFA5),
                icon: Icons.android_rounded,
                label: 'APK',
                size: size,
              ),
            ),
          ),
        );
      }
      return _buildUniformSheet(
        color: const Color(0xFF00BFA5),
        icon: Icons.android_rounded,
        label: 'APK',
        size: size,
      );
    }

    if (item.extension == 'pdf') {
      return _buildUniformSheet(
        color: const Color(0xFFEF5350),
        icon: Icons.picture_as_pdf_rounded,
        label: 'PDF',
        size: size,
      );
    }

    if (item.extension == 'html' || item.extension == 'htm') {
      return _buildUniformSheet(
        color: const Color(0xFF2196F3),
        icon: Icons.public_rounded,
        label: 'HTML',
        size: size,
      );
    }

    if (item.extension == 'doc' || item.extension == 'docx') {
      return _buildUniformSheet(
        color: const Color(0xFF1976D2),
        icon: Icons.description_rounded,
        label: 'DOC',
        size: size,
      );
    }

    if (item.extension == 'xls' ||
        item.extension == 'xlsx' ||
        item.extension == 'csv') {
      return _buildUniformSheet(
        color: const Color(0xFF2E7D32),
        icon: Icons.table_chart_rounded,
        label: 'XLS',
        size: size,
      );
    }

    if (item.isAudio) {
      return _buildUniformSheet(
        color: const Color(0xFFE91E63),
        icon: Icons.music_note_rounded,
        label: item.extension.isEmpty ? 'MP3' : item.extension.toUpperCase(),
        size: size,
      );
    }

    if (item.isArchive) {
      return _buildUniformSheet(
        color: const Color(0xFF795548),
        icon: Icons.folder_zip_rounded,
        label: item.extension.isEmpty ? 'ZIP' : item.extension.toUpperCase(),
        size: size,
      );
    }

    if (item.isTextEditable) {
      return _buildUniformSheet(
        color: const Color(0xFF1E88E5),
        icon: Icons.code_rounded,
        label: item.extension.isEmpty ? 'TXT' : item.extension.toUpperCase(),
        size: size,
      );
    }

    return _buildUniformSheet(
      color: const Color(0xFF607D8B),
      icon: Icons.insert_drive_file_rounded,
      label: item.extension.isEmpty ? 'FILE' : item.extension.toUpperCase(),
      size: size,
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
    final drawColor =
        item.isHidden ? baseColor.withValues(alpha: 0.45) : baseColor;
    final hasAppIcon = _folderAppIconPath != null &&
        File(_folderAppIconPath!).existsSync();

    return Stack(
      alignment: Alignment.center,
      children: [
        CustomPaint(
          size: Size(size * 0.96, size * 0.84),
          painter: _EsFolderPainter(color: drawColor),
        ),
        if (hasAppIcon)
          Positioned(
            bottom: size * 0.16,
            child: Container(
              width: size * 0.46,
              height: size * 0.46,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 3,
                  ),
                ],
              ),
              child: ClipOval(
                child: Image.file(
                  File(_folderAppIconPath!),
                  fit: BoxFit.cover,
                ),
              ),
            ),
          )
        else if (overlay != null)
          Positioned(
            bottom: size * 0.22,
            child: Icon(
              overlay,
              size: size * 0.38,
              color: Colors.white,
            ),
          ),
      ],
    );
  }

  Widget _buildUniformSheet({
    required Color color,
    required IconData icon,
    required String label,
    required double size,
  }) {
    final shortLabel = label.length > 4 ? label.substring(0, 4) : label;
    return Container(
      width: size * 0.88,
      height: size * 0.88,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(11),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.25),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: size * 0.42),
          if (size >= 34) ...[
            const SizedBox(height: 2),
            Text(
              shortLabel,
              style: TextStyle(
                color: Colors.white,
                fontSize: (size * 0.16).clamp(7.5, 11.0),
                fontWeight: FontWeight.bold,
                height: 1.0,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EsFolderPainter extends CustomPainter {
  final Color color;

  const _EsFolderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = w * 0.09;
    final tabH = h * 0.16;
    final tabW = w * 0.42;

    // Back tab (slightly darker shade for ES depth)
    final hsl = HSLColor.fromColor(color);
    final backColor = hsl
        .withLightness((hsl.lightness - 0.08).clamp(0.0, 1.0))
        .toColor();

    final tabPath = Path()
      ..moveTo(0, tabH + r)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..lineTo(tabW - r * 0.6, 0)
      ..quadraticBezierTo(tabW, 0, tabW + r * 0.8, tabH)
      ..lineTo(w - r, tabH)
      ..quadraticBezierTo(w, tabH, w, tabH + r)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..close();
    canvas.drawPath(tabPath, Paint()..color = backColor);

    // Front folder body (vibrant main color)
    final bodyTop = tabH * 0.85;
    final bodyRect = RRect.fromLTRBR(
      0,
      bodyTop,
      w,
      h,
      Radius.circular(r),
    );
    canvas.drawRRect(bodyRect, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _EsFolderPainter oldDelegate) =>
      oldDelegate.color != color;
}
