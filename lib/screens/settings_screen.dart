import 'package:flutter/material.dart';
import '../state/file_manager_controller.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatelessWidget {
  final FileManagerController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          return ListView(
            padding: const EdgeInsets.all(14),
            children: [
              _sectionTitle('الثيمات والمظهر'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 2.05,
                    ),
                    itemCount: AppTheme.presets.length,
                    itemBuilder: (_, idx) {
                      final meta = AppTheme.presets[idx];
                      final selected = controller.themePreset == meta.preset;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => controller.setThemePreset(meta.preset),
                        child: Container(
                          padding: const EdgeInsets.all(10),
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
                                radius: 16,
                                backgroundColor: meta.primary,
                                child: Icon(
                                  selected ? Icons.check : meta.icon,
                                  color: Colors.white,
                                  size: 17,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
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
                                    Text(
                                      meta.subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        color: meta.isDark
                                            ? Colors.white70
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _sectionTitle('التصفح والملفات'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      title: const Text('عرض الملفات المخفية'),
                      subtitle: const Text(
                          'إظهار الملفات والمجلدات التي تبدأ بنقطة (.)'),
                      value: controller.showHiddenFiles,
                      onChanged: controller.setShowHiddenFiles,
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      title: const Text('تجاهل .nomedia'),
                      subtitle: const Text(
                          'عرض الوسائط داخل المجلدات المخفية عن المعرض'),
                      value: controller.ignoreNomedia,
                      onChanged: controller.setIgnoreNomedia,
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      title: const Text('استخدام سلة المحذوفات'),
                      subtitle: const Text(
                          'نقل الملفات المحذوفة إلى السلة لإمكانية استعادتها'),
                      value: controller.useRecycleBin,
                      onChanged: controller.setUseRecycleBin,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _sectionTitle('الأذونات والنظام'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        controller.hasPermission
                            ? Icons.verified_user_rounded
                            : Icons.warning_amber_rounded,
                        color: controller.hasPermission
                            ? Colors.green
                            : Colors.orange,
                      ),
                      title: const Text('إذن الوصول لجميع الملفات'),
                      subtitle: Text(
                        controller.hasPermission
                            ? 'مفعّل'
                            : 'غير مفعّل - اضغط للتفعيل',
                      ),
                      onTap: () => controller.requestPermission(),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.history_rounded),
                      title: const Text('مسح السجل'),
                      onTap: () {
                        controller.clearHistory();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم مسح السجل')),
                        );
                      },
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.app_settings_alt_rounded),
                      title: const Text('إعادة تعيين التطبيقات الافتراضية'),
                      subtitle: const Text('إلغاء اختيارات "دائماً" عند فتح الملفات'),
                      onTap: () async {
                        await controller.clearDefaultApps();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('تم مسح التطبيقات الافتراضية')),
                          );
                        }
                      },
                    ),
                    const Divider(),
                    const ListTile(
                      leading: Icon(Icons.code_rounded),
                      title: Text('تطوير زيد الريمي'),
                      subtitle:
                          Text('الإصدار 1.7.0 — بخط القاهرة وبدون إعلانات'),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.bold,
          color: Colors.grey,
        ),
      ),
    );
  }
}
