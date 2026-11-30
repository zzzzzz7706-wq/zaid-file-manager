import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

class TextEditorScreen extends StatefulWidget {
  final String? filePath;
  final String defaultDirectory;

  const TextEditorScreen({
    super.key,
    this.filePath,
    required this.defaultDirectory,
  });

  @override
  State<TextEditorScreen> createState() => _TextEditorScreenState();
}

class _TextEditorScreenState extends State<TextEditorScreen> {
  final TextEditingController _controller = TextEditingController();
  String? _currentPath;
  bool _loading = true;
  bool _modified = false;
  double _fontSize = 14;

  @override
  void initState() {
    super.initState();
    _currentPath = widget.filePath;
    _load();
  }

  Future<void> _load() async {
    if (_currentPath != null) {
      try {
        final file = File(_currentPath!);
        if (await file.exists()) {
          final size = await file.length();
          if (size > 2 * 1024 * 1024) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('الملف كبير جداً للتحرير المباشر (>2MB)')),
              );
            }
          } else {
            _controller.text = await file.readAsString();
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر قراءة الملف: $e')),
          );
        }
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_currentPath == null) {
      final nameCtrl = TextEditingController(text: 'note.txt');
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('حفظ ملف جديد'),
          content: TextField(
            controller: nameCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'اسم الملف',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      );
      if (confirmed != true || nameCtrl.text.trim().isEmpty) return;
      _currentPath = p.join(widget.defaultDirectory, nameCtrl.text.trim());
    }

    try {
      await File(_currentPath!).writeAsString(_controller.text);
      setState(() => _modified = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم الحفظ في ${p.basename(_currentPath!)}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ أثناء الحفظ: $e')),
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title =
        _currentPath == null ? 'محرر النص - ملف جديد' : p.basename(_currentPath!);
    return Scaffold(
      appBar: AppBar(
        title: Text(_modified ? '$title *' : title),
        actions: [
          IconButton(
            icon: const Icon(Icons.text_decrease_rounded),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize - 2).clamp(10, 28)),
          ),
          IconButton(
            icon: const Icon(Icons.text_increase_rounded),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize + 2).clamp(10, 28)),
          ),
          IconButton(
            icon: const Icon(Icons.save_rounded),
            tooltip: 'حفظ',
            onPressed: _save,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: _controller,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: _fontSize,
                  height: 1.45,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: 'اكتب النص أو الكود هنا...',
                ),
                onChanged: (_) {
                  if (!_modified) setState(() => _modified = true);
                },
              ),
            ),
    );
  }
}
