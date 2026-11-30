import 'package:flutter/material.dart';
import 'screens/main_shell.dart';
import 'state/file_manager_controller.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = FileManagerController();
  await controller.init();
  runApp(ZaidFileManagerApp(controller: controller));
}

class ZaidFileManagerApp extends StatelessWidget {
  final FileManagerController controller;

  const ZaidFileManagerApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'مدير الملفات',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.fromPreset(controller.themePreset),
          builder: (context, child) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: MainShell(controller: controller),
        );
      },
    );
  }
}
