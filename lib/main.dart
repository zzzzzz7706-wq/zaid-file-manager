import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
          locale: const Locale('ar'),
          supportedLocales: const [
            Locale('ar'),
            Locale('en'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          themeMode: controller.themeMode,
          theme: AppTheme.light(controller.accentColor),
          darkTheme: AppTheme.dark(controller.accentColor),
          home: MainShell(controller: controller),
        );
      },
    );
  }
}
