import 'dart:io';
import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../services/native_channel.dart';

class AppHandlerOption {
  final String key;
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final String? iconPath;
  final String? packageName;
  final String? activityName;

  const AppHandlerOption({
    required this.key,
    required this.label,
    this.icon,
    this.iconColor,
    this.iconPath,
    this.packageName,
    this.activityName,
  });
}

class OpenWithResult {
  final AppHandlerOption option;
  final bool always;

  const OpenWithResult({required this.option, required this.always});
}

class OpenWithDialog extends StatefulWidget {
  final FileItem item;
  final List<AppHandlerOption> builtInOptions;

  const OpenWithDialog({
    super.key,
    required this.item,
    required this.builtInOptions,
  });

  static Future<OpenWithResult?> show(
    BuildContext context, {
    required FileItem item,
    required List<AppHandlerOption> builtInOptions,
  }) {
    return showDialog<OpenWithResult>(
      context: context,
      builder: (_) => OpenWithDialog(
        item: item,
        builtInOptions: builtInOptions,
      ),
    );
  }

  @override
  State<OpenWithDialog> createState() => _OpenWithDialogState();
}

class _OpenWithDialogState extends State<OpenWithDialog> {
  List<AppHandlerOption> _options = [];
  int _selectedIndex = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _options = List.from(widget.builtInOptions);
    _loadInstalledApps();
  }

  Future<void> _loadInstalledApps() async {
    final apps = await NativeChannel.getAppsForFile(widget.item.path);
    if (!mounted) return;
    final external = apps
        .map((m) => AppHandlerOption(
              key: 'ext:${m['packageName']}/${m['activityName']}',
              label: m['label'] ?? '',
              iconPath: m['iconPath'],
              packageName: m['packageName'],
              activityName: m['activityName'],
            ))
        .toList();
    setState(() {
      _options = [...widget.builtInOptions, ...external];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 540),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: Text(
                'تحديد',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(height: 1),
            if (_loading && _options.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              )
            else if (_options.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('لا يوجد تطبيق مناسب لفتح هذا الملف'),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _options.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, idx) {
                    final opt = _options[idx];
                    final selected = idx == _selectedIndex;
                    final hasIconFile = opt.iconPath != null &&
                        opt.iconPath!.isNotEmpty &&
                        File(opt.iconPath!).existsSync();

                    return InkWell(
                      onTap: () => setState(() => _selectedIndex = idx),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            if (hasIconFile)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.file(
                                  File(opt.iconPath!),
                                  width: 34,
                                  height: 34,
                                  fit: BoxFit.cover,
                                ),
                              )
                            else
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: (opt.iconColor ?? primary)
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  opt.icon ?? Icons.apps_rounded,
                                  color: opt.iconColor ?? primary,
                                  size: 21,
                                ),
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                opt.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Icon(
                              selected
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              color: selected ? primary : Colors.grey.shade400,
                              size: 23,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            const Divider(height: 1),
            if (_options.isNotEmpty)
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: const BorderRadius.only(
                        bottomRight: Radius.circular(16),
                      ),
                      onTap: () => Navigator.pop(
                        context,
                        OpenWithResult(
                          option: _options[_selectedIndex],
                          always: true,
                        ),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          'دائماً',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 44,
                    color: Colors.grey.withValues(alpha: 0.25),
                  ),
                  Expanded(
                    child: InkWell(
                      borderRadius: const BorderRadius.only(
                        bottomLeft: Radius.circular(16),
                      ),
                      onTap: () => Navigator.pop(
                        context,
                        OpenWithResult(
                          option: _options[_selectedIndex],
                          always: false,
                        ),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          'هذه المرة فقط',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
