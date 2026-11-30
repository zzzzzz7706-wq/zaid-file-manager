import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../state/file_manager_controller.dart';
import '../theme/app_theme.dart';

class EsDrawer extends StatefulWidget {
  final FileManagerController controller;
  final void Function(FileCategory category) onOpenCategory;
  final VoidCallback onOpenAnalyzer;
  final VoidCallback onOpenRecycleBin;
  final VoidCallback onOpenTextEditor;
  final VoidCallback onOpenWifiServer;
  final VoidCallback onOpenSettings;

  const EsDrawer({
    super.key,
    required this.controller,
    required this.onOpenCategory,
    required this.onOpenAnalyzer,
    required this.onOpenRecycleBin,
    required this.onOpenTextEditor,
    required this.onOpenWifiServer,
    required this.onOpenSettings,
  });

  @override
  State<EsDrawer> createState() => _EsDrawerState();
}

class _EsDrawerState extends State<EsDrawer> {
  bool _favoritesExpanded = false;
  bool _localExpanded = true;
  bool _libraryExpanded = false;
  bool _toolsExpanded = true;

  void _showThemePicker(BuildContext context) {
    final c = widget.controller;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: c,
        builder: (_, __) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'اختر الثيم المفضل',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.35,
                ),
                itemCount: AppTheme.presets.length,
                itemBuilder: (_, idx) {
                  final meta = AppTheme.presets[idx];
                  final selected = c.themePreset == meta.preset;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      c.setThemePreset(meta.preset);
                      Navigator.pop(ctx);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: meta.bgGradient,
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? meta.primary
                              : Colors.grey.withValues(alpha: 0.35),
                          width: selected ? 2.4 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 15,
                            backgroundColor: meta.primary,
                            child: Icon(
                              selected ? Icons.check : meta.icon,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              meta.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: meta.isDark
                                    ? Colors.white
                                    : Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentThemeMeta = AppTheme.metaOf(c.themePreset);

    return Drawer(
      width: MediaQuery.of(context).size.width * 0.78,
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          return SafeArea(
            child: Column(
              children: [
                // Header
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        currentThemeMeta.primary,
                        currentThemeMeta.secondary,
                      ],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          currentThemeMeta.icon,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'مدير الملفات',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'المتاح: ${FormatUtils.formatSize(c.storageInfo.freeBytes)}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Scrollable items
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    children: [
                      _sectionHeader(
                        icon: Icons.star_rounded,
                        title: 'مفضلة',
                        expanded: _favoritesExpanded,
                        onTap: () => setState(
                            () => _favoritesExpanded = !_favoritesExpanded),
                      ),
                      if (_favoritesExpanded) ...[
                        for (final fav in c.favorites)
                          _subTile(
                            p.basename(fav).isEmpty
                                ? 'التخزين الداخلي'
                                : p.basename(fav),
                            onTap: () {
                              Navigator.pop(context);
                              c.openLocalPath(fav);
                            },
                          ),
                      ],

                      _sectionHeader(
                        icon: Icons.smartphone_rounded,
                        title: 'محلي',
                        expanded: _localExpanded,
                        onTap: () =>
                            setState(() => _localExpanded = !_localExpanded),
                      ),
                      if (_localExpanded) ...[
                        _subTile('الصفحة الرئيسية', onTap: () {
                          Navigator.pop(context);
                          c.openHomeTab();
                        }),
                        _subTile('التخزين الداخلي', onTap: () {
                          Navigator.pop(context);
                          c.openLocalPath(c.rootPath);
                        }),
                        _subTile('التنزيلات (Download)', onTap: () {
                          Navigator.pop(context);
                          c.openLocalPath(p.join(c.rootPath, 'Download'));
                        }),
                        _subTile('مجلد Android/data', onTap: () {
                          Navigator.pop(context);
                          c.openLocalPath(p.join(c.rootPath, 'Android', 'data'));
                        }),
                      ],

                      _sectionHeader(
                        icon: Icons.photo_library_rounded,
                        title: 'مكتبة',
                        expanded: _libraryExpanded,
                        onTap: () => setState(
                            () => _libraryExpanded = !_libraryExpanded),
                      ),
                      if (_libraryExpanded) ...[
                        _subTile('صور', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenCategory(FileCategory.images);
                        }),
                        _subTile('أفلام', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenCategory(FileCategory.videos);
                        }),
                        _subTile('موسيقى', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenCategory(FileCategory.music);
                        }),
                        _subTile('مستندات', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenCategory(FileCategory.documents);
                        }),
                        _subTile('تطبيقات', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenCategory(FileCategory.apps);
                        }),
                        _subTile('الملفات المضغوطة', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenCategory(FileCategory.archives);
                        }),
                      ],

                      ListTile(
                        dense: true,
                        leading: Icon(Icons.wifi_tethering_rounded,
                            color: isDark ? Colors.white70 : Colors.black54,
                            size: 22),
                        title: const Text('الشبكة (مشاركة Wi-Fi)',
                            style: TextStyle(fontSize: 14.5)),
                        onTap: () {
                          Navigator.pop(context);
                          widget.onOpenWifiServer();
                        },
                      ),

                      _sectionHeader(
                        icon: Icons.build_rounded,
                        title: 'أدوات',
                        expanded: _toolsExpanded,
                        onTap: () =>
                            setState(() => _toolsExpanded = !_toolsExpanded),
                      ),
                      if (_toolsExpanded) ...[
                        _subTile('محلل المساحة والمنظف', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenAnalyzer();
                        }),
                        _subTile('محرر النص', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenTextEditor();
                        }),
                        _subTile('سلة المحذوفات', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenRecycleBin();
                        }),
                        _subTile('الملفات الكبيرة', onTap: () {
                          Navigator.pop(context);
                          widget.onOpenCategory(FileCategory.largeFiles);
                        }),
                      ],

                      const Divider(height: 16),

                      SwitchListTile.adaptive(
                        dense: true,
                        title: const Text('عرض الملفات المخفية',
                            style: TextStyle(fontSize: 14)),
                        value: c.showHiddenFiles,
                        onChanged: (v) => c.setShowHiddenFiles(v),
                      ),
                      SwitchListTile.adaptive(
                        dense: true,
                        title: const Text('تجاهل .nomedia',
                            style: TextStyle(fontSize: 14)),
                        value: c.ignoreNomedia,
                        onChanged: (v) => c.setIgnoreNomedia(v),
                      ),

                      const Divider(height: 16),

                      ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.palette_rounded,
                          size: 21,
                          color: primary,
                        ),
                        title: const Text('المظهر والثيمات',
                            style: TextStyle(fontSize: 14.5)),
                        trailing: Text(
                          currentThemeMeta.title,
                          style: TextStyle(
                              fontSize: 11.5,
                              color: primary,
                              fontWeight: FontWeight.w600),
                        ),
                        onTap: () {
                          Navigator.pop(context);
                          _showThemePicker(context);
                        },
                      ),
                      ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.settings_rounded,
                          size: 21,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                        title: const Text('إعدادات',
                            style: TextStyle(fontSize: 14.5)),
                        onTap: () {
                          Navigator.pop(context);
                          widget.onOpenSettings();
                        },
                      ),
                      ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.exit_to_app_rounded,
                          size: 21,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                        title: const Text('خروج',
                            style: TextStyle(fontSize: 14.5)),
                        onTap: () => SystemNavigator.pop(),
                      ),
                    ],
                  ),
                ),

                // Custom Drawer Footer: تطوير زيد الريمي
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: isDark ? 0.14 : 0.08),
                    border: Border(
                      top: BorderSide(
                        color: primary.withValues(alpha: 0.18),
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.code_rounded, size: 17, color: primary),
                      const SizedBox(width: 7),
                      Text(
                        'تطوير زيد الريمي',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    required bool expanded,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListTile(
      dense: true,
      leading: Icon(icon,
          size: 22, color: isDark ? Colors.white70 : Colors.black54),
      title: Text(
        title,
        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500),
      ),
      trailing: Icon(
        expanded
            ? Icons.keyboard_arrow_up_rounded
            : Icons.keyboard_arrow_down_rounded,
        size: 20,
        color: isDark ? Colors.white54 : Colors.black45,
      ),
      onTap: onTap,
    );
  }

  Widget _subTile(String title, {required VoidCallback onTap}) {
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -2),
      contentPadding: const EdgeInsetsDirectional.only(start: 56, end: 16),
      title: Text(title, style: const TextStyle(fontSize: 13.5)),
      onTap: onTap,
    );
  }
}
