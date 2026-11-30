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
              _sectionTitle('المظهر والألوان'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.brightness_6_rounded),
                      title: const Text('وضع المظهر'),
                      trailing: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                              value: ThemeMode.light, label: Text('فاتح')),
                          ButtonSegment(
                              value: ThemeMode.dark, label: Text('داكن')),
                          ButtonSegment(
                              value: ThemeMode.system, label: Text('تلقائي')),
                        ],
                        selected: {controller.themeMode},
                        onSelectionChanged: (s) =>
                            controller.setThemeMode(s.first),
                      ),
                    ),
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('اللون الرئيسي',
                              style: TextStyle(fontWeight: FontWeight.w500)),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 12,
                            children: AppTheme.accentChoices.map((color) {
                              final selected = controller.accentColor.toARGB32() ==
                                  color.toARGB32();
                              return GestureDetector(
                                onTap: () => controller.setAccentColor(color),
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: color,
                                    shape: BoxShape.circle,
                                    border: selected
                                        ? Border.all(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                            width: 3,
                                          )
                                        : null,
                                  ),
                                  child: selected
                                      ? const Icon(Icons.check,
                                          color: Colors.white, size: 18)
                                      : null,
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _sectionTitle('التصفح والملفات'),
              Card(
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      title: const Text('عرض الملفات المخفية'),
                      subtitle: const Text('إظهار الملفات والمجلدات التي تبدأ بنقطة (.)'),
                      value: controller.showHiddenFiles,
                      onChanged: controller.setShowHiddenFiles,
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      title: const Text('تجاهل .nomedia'),
                      subtitle: const Text('عرض الوسائط داخل المجلدات المخفية عن المعرض'),
                      value: controller.ignoreNomedia,
                      onChanged: controller.setIgnoreNomedia,
                    ),
                    const Divider(),
                    SwitchListTile.adaptive(
                      title: const Text('استخدام سلة المحذوفات'),
                      subtitle: const Text('نقل الملفات المحذوفة إلى السلة لإمكانية استعادتها'),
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
                        controller.hasPermission ? 'مفعّل' : 'غير مفعّل - اضغط للتفعيل',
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
                    const ListTile(
                      leading: Icon(Icons.info_outline_rounded),
                      title: Text('مدير الملفات Pro'),
                      subtitle: Text('الإصدار 1.0.0 — خفيف وسريع وبدون إعلانات'),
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
