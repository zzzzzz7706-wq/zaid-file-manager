import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../services/native_channel.dart';
import '../state/file_manager_controller.dart';
import '../widgets/file_icon_widget.dart';
import '../widgets/theme_background.dart';
import 'archive_viewer_screen.dart';
import 'duplicate_finder_screen.dart';
import 'image_viewer_screen.dart';
import 'music_player_screen.dart';
import 'text_editor_screen.dart';
import 'video_player_screen.dart';
import 'whatsapp_saver_screen.dart';

class HomeDashboard extends StatelessWidget {
  final FileManagerController controller;
  final void Function(FileCategory category) onOpenCategory;
  final VoidCallback onOpenAnalyzer;
  final VoidCallback onOpenRecycleBin;
  final VoidCallback onOpenTextEditor;
  final VoidCallback onOpenWifiServer;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenHistory;

  const HomeDashboard({
    super.key,
    required this.controller,
    required this.onOpenCategory,
    required this.onOpenAnalyzer,
    required this.onOpenRecycleBin,
    required this.onOpenTextEditor,
    required this.onOpenWifiServer,
    required this.onOpenSettings,
    required this.onOpenHistory,
  });

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return 'منذ ${diff.inDays} يوم';
  }

  Future<void> _openRecentItem(BuildContext context, FileItem item) async {
    controller.recordHistory(item.path);
    if (item.isImage) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ImageViewerScreen(imagePaths: [item.path], initialIndex: 0),
        ),
      );
    } else if (item.isAudio) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              MusicPlayerScreen(audioPaths: [item.path], initialIndex: 0),
        ),
      );
    } else if (item.isVideo) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              VideoPlayerScreen(videoPaths: [item.path], initialIndex: 0),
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

  @override
  Widget build(BuildContext context) {
    final storage = controller.storageInfo;
    final pct = storage.usedPercent;
    final pctInt = storage.usedPercentInt;
    final ringColor = pct > 0.85
        ? const Color(0xFFFF5722)
        : pct > 0.7
            ? const Color(0xFFFF9800)
            : Theme.of(context).colorScheme.primary;
    final recent = controller.recentPreviewFiles;

    return ThemeBackground(
      preset: controller.themePreset,
      isBrowser: false,
      child: RefreshIndicator(
        onRefresh: () => controller.refreshPermissionAndStorage(),
        child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 24),
        children: [
          if (!controller.hasPermission)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                color: Colors.amber.withValues(alpha: 0.16),
                child: ListTile(
                  leading: const Icon(Icons.folder_off_rounded,
                      color: Colors.orange),
                  title: const Text(
                    'يلزم إذن الوصول لجميع الملفات',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'اضغط هنا لتفعيل الإذن وتصفح جميع ملفات الجهاز',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: FilledButton(
                    onPressed: () => controller.requestPermission(),
                    child: const Text('تفعيل'),
                  ),
                ),
              ),
            ),

          // Row 1: 5 ES-style Media Category Circles
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _mediaCircle(
                  label: 'صور',
                  icon: Icons.photo_rounded,
                  color: const Color(0xFFFFC107),
                  onTap: () => onOpenCategory(FileCategory.images),
                ),
                _mediaCircle(
                  label: 'أفلام',
                  icon: Icons.videocam_rounded,
                  color: const Color(0xFFBA68C8),
                  onTap: () => onOpenCategory(FileCategory.videos),
                ),
                _mediaCircle(
                  label: 'مستندات',
                  icon: Icons.description_rounded,
                  color: const Color(0xFF2196F3),
                  onTap: () => onOpenCategory(FileCategory.documents),
                ),
                _mediaCircle(
                  label: 'موسيقى',
                  icon: Icons.music_note_rounded,
                  color: const Color(0xFFFF5277),
                  onTap: () => onOpenCategory(FileCategory.music),
                ),
                _mediaCircle(
                  label: 'تطبيقات',
                  icon: Icons.android_rounded,
                  color: const Color(0xFF26C6DA),
                  onTap: () => onOpenCategory(FileCategory.apps),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Row 2: Internal Storage Ring Card + Storage Analyzer Card
          Row(
            children: [
              Expanded(
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => controller.openLocalPath(controller.rootPath),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 14),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 46,
                            height: 46,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                CircularProgressIndicator(
                                  value: pct,
                                  strokeWidth: 4.5,
                                  backgroundColor:
                                      Colors.grey.withValues(alpha: 0.2),
                                  color: ringColor,
                                ),
                                Text(
                                  '$pctInt%',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: ringColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'التخزين الداخلي',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${FormatUtils.formatSize(storage.usedBytes)} / ${FormatUtils.formatSize(storage.totalBytes)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: onOpenAnalyzer,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.pie_chart_rounded,
                              color: Theme.of(context).colorScheme.primary,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pct > 0.85
                                      ? 'المساحة ممتلئة'
                                      : 'محلل المساحة',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 3),
                                const Text(
                                  'لتنظيف المزيد من الملفات',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          // External / USB OTG Storage Volumes (if plugged in)
          for (final extVol
              in controller.storageVolumes.where((v) => v.isRemovable)) ...[
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF8F00).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.usb_rounded, color: Color(0xFFFF8F00)),
                ),
                title: Text(
                  extVol.label,
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${FormatUtils.formatSize(extVol.usedBytes)} / ${FormatUtils.formatSize(extVol.totalBytes)} (${extVol.usedPercentInt}%)',
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => controller.openLocalSlot(0, dirPath: extVol.rootPath),
              ),
            ),
          ],

          const SizedBox(height: 10),

          // Quick Tabs Launcher: محلي 1 | محلي 2 | الوضع المزدوج (MT)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () =>
                          controller.openLocalSlot(0, dirPath: controller.rootPath),
                      icon: const Icon(Icons.folder_rounded, size: 18),
                      label: const Text('محلي 1',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () =>
                          controller.openLocalSlot(1, dirPath: controller.rootPath),
                      icon: const Icon(Icons.folder_copy_rounded, size: 18),
                      label: const Text('محلي 2',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'الوضع المزدوج (محلي 1 + محلي 2)',
                    onPressed: () => controller.toggleDualPane(),
                    icon: const Icon(Icons.splitscreen_rounded, size: 20),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Row 3 & 4: 10 Quick Tools Card
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
              child: GridView.count(
                crossAxisCount: 5,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 14,
                crossAxisSpacing: 4,
                childAspectRatio: 0.85,
                children: [
                  _toolItem(
                    label: 'منظف',
                    icon: Icons.cleaning_services_rounded,
                    color: const Color(0xFF00BFA5),
                    onTap: onOpenAnalyzer,
                  ),
                  _toolItem(
                    label: 'التنزيلات',
                    icon: Icons.download_rounded,
                    color: const Color(0xFF42A5F5),
                    onTap: () => controller
                        .openLocalPath(p.join(controller.rootPath, 'Download')),
                  ),
                  _toolItem(
                    label: 'مضغوطة',
                    icon: Icons.folder_zip_rounded,
                    color: const Color(0xFF8D6E63),
                    onTap: () => onOpenCategory(FileCategory.archives),
                  ),
                  _toolItem(
                    label: 'المرسل',
                    icon: Icons.wifi_tethering_rounded,
                    color: const Color(0xFFFFB300),
                    onTap: onOpenWifiServer,
                  ),
                  _toolItem(
                    label: 'محرر النص',
                    icon: Icons.edit_note_rounded,
                    color: const Color(0xFF3949AB),
                    onTap: onOpenTextEditor,
                  ),
                  _toolItem(
                    label: 'المكررات',
                    icon: Icons.filter_none_rounded,
                    color: const Color(0xFF00ACC1),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            DuplicateFinderScreen(controller: controller),
                      ),
                    ),
                  ),
                  _toolItem(
                    label: 'المحذوفات',
                    icon: Icons.delete_outline_rounded,
                    color: const Color(0xFF7E57C2),
                    onTap: onOpenRecycleBin,
                  ),
                  _toolItem(
                    label: 'حالات واتساب',
                    icon: Icons.downloading_rounded,
                    color: const Color(0xFF25D366),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            WhatsappSaverScreen(rootPath: controller.rootPath),
                      ),
                    ),
                  ),
                  _toolItem(
                    label: 'Android/data',
                    icon: Icons.android_rounded,
                    color: const Color(0xFF43A047),
                    onTap: () => controller.openLocalPath(
                        p.join(controller.rootPath, 'Android', 'data')),
                  ),
                  _toolItem(
                    label: 'الإعدادات',
                    icon: Icons.tune_rounded,
                    color: const Color(0xFF546E7A),
                    onTap: onOpenSettings,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Recent Files Card with Inline Preview (exact match to new video!)
          Card(
            child: Column(
              children: [
                ListTile(
                  title: const Text(
                    'الملفات التي تم تنزيلها مؤخراً',
                    style:
                        TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                  ),
                  trailing: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.visibility_rounded,
                          size: 19, color: Colors.grey),
                      SizedBox(width: 6),
                      Icon(Icons.chevron_right_rounded, color: Colors.grey),
                    ],
                  ),
                  onTap: () => onOpenCategory(FileCategory.recent),
                ),
                if (recent.isNotEmpty) ...[
                  const Divider(height: 1),
                  ...recent.take(4).map((item) => ListTile(
                        dense: true,
                        leading: FileIconWidget(item: item, size: 40),
                        title: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          '${_relativeTime(item.modified)}  •  ${FormatUtils.formatSize(item.size)}',
                          style:
                              const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                        onTap: () => _openRecentItem(context, item),
                      )),
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),

          // History Card
          Card(
            child: ListTile(
              title: const Text(
                'المحفوظات',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: controller.existingHistory.isNotEmpty
                  ? Text(
                      '${controller.existingHistory.length} ملف مفتوح مؤخراً',
                      style: const TextStyle(fontSize: 11.5))
                  : null,
              trailing: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.history_rounded, size: 19, color: Colors.grey),
                  SizedBox(width: 6),
                  Icon(Icons.chevron_right_rounded, color: Colors.grey),
                ],
              ),
              onTap: onOpenHistory,
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _mediaCircle({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: 25),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolItem({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11),
          ),
        ],
      ),
    );
  }
}
