import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../services/power_tools_service.dart';
import '../state/file_manager_controller.dart';
import '../widgets/file_icon_widget.dart';

class DuplicateFinderScreen extends StatefulWidget {
  final FileManagerController controller;

  const DuplicateFinderScreen({super.key, required this.controller});

  @override
  State<DuplicateFinderScreen> createState() => _DuplicateFinderScreenState();
}

class _DuplicateFinderScreenState extends State<DuplicateFinderScreen> {
  List<DuplicateGroup> _groups = [];
  final Set<String> _selected = {};
  bool _scanning = true;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _selected.clear();
    });
    final res =
        await PowerToolsService.findDuplicates(widget.controller.rootPath);
    if (mounted) {
      setState(() {
        _groups = res;
        _scanning = false;
      });
    }
  }

  void _autoSelectExtras() {
    _selected.clear();
    for (final g in _groups) {
      for (int i = 1; i < g.files.length; i++) {
        _selected.add(g.files[i].path);
      }
    }
    setState(() {});
  }

  int get _totalWasted =>
      _groups.fold(0, (sum, g) => sum + g.wastedBytes);

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty) return;
    await widget.controller.deletePaths(_selected.toList());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حذف ${_selected.length} ملف مكرر بنجاح')),
      );
    }
    await _scan();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('كاشف الملفات المكررة'),
        actions: [
          if (!_scanning && _groups.isNotEmpty)
            TextButton(
              onPressed: _autoSelectExtras,
              child: const Text(
                'تحديد الزائد',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _scanning ? null : _scan,
          ),
        ],
      ),
      body: _scanning
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 14),
                  Text('جاري فحص الملفات المتطابقة...'),
                ],
              ),
            )
          : _groups.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_rounded,
                          size: 64, color: Colors.green),
                      SizedBox(height: 12),
                      Text('ممتاز! لا توجد ملفات مكررة في جهازك',
                          style: TextStyle(fontSize: 15)),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'المجموعات المكررة: ${_groups.length}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'مساحة مهدرة: ${FormatUtils.formatSize(_totalWasted)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.deepOrange,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _groups.length,
                        itemBuilder: (context, gIdx) {
                          final g = _groups[gIdx];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 10, 12, 4),
                                  child: Text(
                                    '${g.files.length} نسخ متطابقة • ${FormatUtils.formatSize(g.fileSize)} لكل ملف',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                ),
                                const Divider(height: 1),
                                ...g.files.map((item) {
                                  final checked = _selected.contains(item.path);
                                  return CheckboxListTile(
                                    dense: true,
                                    value: checked,
                                    onChanged: (v) {
                                      setState(() {
                                        if (v == true) {
                                          _selected.add(item.path);
                                        } else {
                                          _selected.remove(item.path);
                                        }
                                      });
                                    },
                                    secondary:
                                        FileIconWidget(item: item, size: 38),
                                    title: Text(item.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                    subtitle: Text(
                                      item.path,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  );
                                }),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    if (_selected.isNotEmpty)
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                  backgroundColor: Colors.redAccent),
                              onPressed: _deleteSelected,
                              icon: const Icon(Icons.delete_sweep_rounded),
                              label: Text('حذف ${_selected.length} ملف محدد'),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
