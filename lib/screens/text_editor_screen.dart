import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../services/path_resolver.dart';

class TextEditorScreen extends StatefulWidget {
  final String? filePath;
  final String defaultDirectory;
  final bool startInHexMode;

  const TextEditorScreen({
    super.key,
    this.filePath,
    required this.defaultDirectory,
    this.startInHexMode = false,
  });

  @override
  State<TextEditorScreen> createState() => _TextEditorScreenState();
}

class _TextEditorScreenState extends State<TextEditorScreen> {
  final TextEditingController _controller = TextEditingController();
  String? _currentPath;
  bool _loading = true;
  bool _modified = false;
  bool _hexMode = false;
  Uint8List? _rawBytes;
  double _fontSize = 14;

  @override
  void initState() {
    super.initState();
    _currentPath = widget.filePath;
    _hexMode = widget.startInHexMode;
    _load();
  }

  Future<void> _load() async {
    if (_currentPath != null) {
      try {
        final file = File(PathResolver.toFsPath(_currentPath!));
        if (await file.exists()) {
          final size = await file.length();
          final maxRead = size > 512 * 1024 ? 512 * 1024 : size;
          final raf = await file.open();
          _rawBytes = await raf.read(maxRead);
          await raf.close();

          if (!_hexMode) {
            try {
              _controller.text = utf8.decode(_rawBytes!, allowMalformed: false);
            } catch (_) {
              // Binary file automatically switches to Hex Viewer mode!
              _hexMode = true;
            }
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

  void _formatJson() {
    try {
      final decoded = jsonDecode(_controller.text);
      final pretty = const JsonEncoder.withIndent('  ').convert(decoded);
      _controller.text = pretty;
      setState(() => _modified = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تنسيق كود JSON بنجاح')),
      );
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الملف ليس بصيغة JSON صالحة')),
      );
    }
  }

  Future<void> _save() async {
    if (_hexMode) return;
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
      final fsFile = File(PathResolver.toFsPath(_currentPath!));
      await fsFile.writeAsString(_controller.text);
      _rawBytes = Uint8List.fromList(utf8.encode(_controller.text));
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
    final title = _currentPath == null
        ? 'محرر النص - ملف جديد'
        : p.basename(_currentPath!);
    final isJson = (_currentPath ?? '').toLowerCase().endsWith('.json');

    return Scaffold(
      appBar: AppBar(
        title: Text(_modified ? '$title *' : title),
        actions: [
          if (_rawBytes != null)
            IconButton(
              icon: Icon(
                  _hexMode ? Icons.notes_rounded : Icons.memory_rounded),
              tooltip: _hexMode ? 'وضع النص' : 'عارض Hex الثنائي',
              onPressed: () {
                setState(() {
                  _hexMode = !_hexMode;
                  if (!_hexMode &&
                      _controller.text.isEmpty &&
                      _rawBytes != null) {
                    _controller.text =
                        utf8.decode(_rawBytes!, allowMalformed: true);
                  }
                });
              },
            ),
          if (!_hexMode && isJson)
            IconButton(
              icon: const Icon(Icons.data_object_rounded),
              tooltip: 'تنسيق JSON',
              onPressed: _formatJson,
            ),
          IconButton(
            icon: const Icon(Icons.text_decrease_rounded),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize - 2).clamp(10, 26)),
          ),
          IconButton(
            icon: const Icon(Icons.text_increase_rounded),
            onPressed: () =>
                setState(() => _fontSize = (_fontSize + 2).clamp(10, 26)),
          ),
          if (!_hexMode)
            IconButton(
              icon: const Icon(Icons.save_rounded),
              tooltip: 'حفظ',
              onPressed: _save,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _hexMode
              ? _buildHexView()
              : Padding(
                  padding: const EdgeInsets.all(12),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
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
                ),
    );
  }

  Widget _buildHexView() {
    final bytes = _rawBytes ?? Uint8List(0);
    final rowCount = (bytes.length / 16).ceil();
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ListView.builder(
        padding: const EdgeInsets.all(10),
        itemCount: rowCount,
        itemBuilder: (context, row) {
          final start = row * 16;
          final end = (start + 16).clamp(0, bytes.length);
          final slice = bytes.sublist(start, end);
          final addr = start.toRadixString(16).padLeft(6, '0').toUpperCase();
          final hex = slice
              .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
              .join(' ')
              .padRight(47, ' ');
          final ascii = slice
              .map((b) => (b >= 32 && b <= 126) ? String.fromCharCode(b) : '.')
              .join();
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: Text(
              '$addr  $hex  |$ascii|',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: (_fontSize - 2).clamp(9, 18),
              ),
            ),
          );
        },
      ),
    );
  }
}
