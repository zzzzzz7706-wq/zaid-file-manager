import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../models/file_item.dart';
import '../state/file_manager_controller.dart';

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

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
                      colors: [primary, primary.withValues(alpha: 0.82)],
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
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.folder_copy_rounded,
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
                                color: Colors.white.withValues(alpha: 0.9),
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
                      // Favorites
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
                            p.basename(fav).isEmpty ? 'التخزين الداخلي' : p.basename(fav),
                            onTap: () {
                              Navigator.pop(context);
                              c.openLocalPath(fav);
                            },
                          ),
                      ],

                      // Local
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
                      ],

                      // Library
                      _sectionHeader(
                        icon: Icons.photo_library_rounded,
                        title: 'مكتبة',
                        expanded: _libraryExpanded,
                        onTap: () =>
                            setState(() => _libraryExpanded = !_libraryExpanded),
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

                      // Network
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

                      // Tools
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

                      // Direct Toggles (just like ES File Explorer video!)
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
                          isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                          size: 21,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                        title: const Text('المظهر', style: TextStyle(fontSize: 14.5)),
                        trailing: Text(
                          isDark ? 'داكن' : 'فاتح',
                          style: TextStyle(fontSize: 12, color: primary),
                        ),
                        onTap: () {
                          c.setThemeMode(
                            isDark ? ThemeMode.light : ThemeMode.dark,
                          );
                        },
                      ),
                      ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.settings_rounded,
                          size: 21,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                        title: const Text('إعدادات', style: TextStyle(fontSize: 14.5)),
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
                        title: const Text('خروج', style: TextStyle(fontSize: 14.5)),
                        onTap: () => SystemNavigator.pop(),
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
        expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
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
