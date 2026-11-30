import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../models/recycle_item.dart';
import '../services/recycle_service.dart';

class RecycleBinScreen extends StatefulWidget {
  final String rootPath;

  const RecycleBinScreen({super.key, required this.rootPath});

  @override
  State<RecycleBinScreen> createState() => _RecycleBinScreenState();
}

class _RecycleBinScreenState extends State<RecycleBinScreen> {
  List<RecycleItem> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await RecycleService.listItems(widget.rootPath);
    if (mounted) {
      setState(() {
        _items = items;
        _loading = false;
      });
    }
  }

  Future<void> _emptyBin() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إفراغ سلة المحذوفات'),
        content: const Text('سيتم حذف جميع الملفات في السلة نهائياً. هل أنت متأكد؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إفراغ'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await RecycleService.emptyBin(widget.rootPath);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('سلة المحذوفات'),
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_rounded),
              tooltip: 'إفراغ السلة',
              onPressed: _emptyBin,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.delete_outline_rounded,
                          size: 64, color: Colors.grey),
                      SizedBox(height: 12),
                      Text(
                        'سلة المحذوفات فارغة',
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final item = _items[idx];
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          item.isDirectory
                              ? Icons.folder_rounded
                              : Icons.insert_drive_file_rounded,
                          color: item.isDirectory
                              ? const Color(0xFF56A0FF)
                              : Colors.blueGrey,
                          size: 34,
                        ),
                        title: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${FormatUtils.formatSize(item.size)} • ${FormatUtils.formatShortDate(item.deletedAt)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.restore_rounded,
                                  color: Colors.green),
                              tooltip: 'استعادة',
                              onPressed: () async {
                                await RecycleService.restoreItem(
                                    widget.rootPath, item);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content:
                                            Text('تمت استعادة ${item.name}')),
                                  );
                                }
                                await _load();
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_forever_rounded,
                                  color: Colors.red),
                              tooltip: 'حذف نهائي',
                              onPressed: () async {
                                await RecycleService.deleteForever(
                                    widget.rootPath, item);
                                await _load();
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
