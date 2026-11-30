import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../services/native_channel.dart';
import '../state/file_manager_controller.dart';
import '../widgets/file_dialogs.dart';
import '../widgets/file_icon_widget.dart';
import 'archive_viewer_screen.dart';
import 'image_viewer_screen.dart';
import 'text_editor_screen.dart';

class FileBrowserScreen extends StatelessWidget {
  final FileManagerController controller;

  const FileBrowserScreen({super.key, required this.controller});

  Future<void> _onItemTap(BuildContext context, FileItem item) async {
    if (controller.isSelectionMode) {
      controller.toggleSelect(item.path);
      return;
    }

    if (item.isDirectory) {
      await controller.openLocalPath(item.path);
      return;
    }

    controller.recordHistory(item.path);

    if (item.isImage) {
      final images = controller.currentItems
          .where((e) => !e.isDirectory && e.isImage)
          .map((e) => e.path)
          .toList();
      final idx = images.indexOf(item.path);
      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ImageViewerScreen(
              imagePaths: images,
              initialIndex: idx < 0 ? 0 : idx,
            ),
          ),
        );
      }
    } else if (item.isArchive) {
      if (context.mounted) {
        final extracted = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => ArchiveViewerScreen(archivePath: item.path),
          ),
        );
        if (extracted == true) {
          await controller.refreshCurrentDir();
        }
      }
    } else if (item.isTextEditable) {
      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TextEditorScreen(
              filePath: item.path,
              defaultDirectory: controller.activeTab.path,
            ),
          ),
        );
        await controller.refreshCurrentDir();
      }
    } else {
      final ok = await NativeChannel.openFile(item.path);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا يوجد تطبيق مناسب لفتح هذا الملف')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final currentPath = c.activeTab.path;

    return Column(
      children: [
        // Breadcrumb bar (exact ES File Explorer style)
        _buildBreadcrumbBar(context, currentPath),

        // Main file list/grid
        Expanded(
          child: !c.hasPermission
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.folder_off_rounded,
                          size: 64, color: Colors.orange),
                      const SizedBox(height: 12),
                      const Text('يرجى منح إذن الوصول للملفات أولاً'),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => c.requestPermission(),
                        child: const Text('منح الإذن'),
                      ),
                    ],
                  ),
                )
              : c.isLoadingDir
                  ? const Center(child: CircularProgressIndicator())
                  : c.currentItems.isEmpty
                      ? RefreshIndicator(
                          onRefresh: () => c.refreshCurrentDir(),
                          child: ListView(
                            children: const [
                              SizedBox(height: 140),
                              Center(
                                child: Column(
                                  children: [
                                    Icon(Icons.folder_open_rounded,
                                        size: 64, color: Colors.grey),
                                    SizedBox(height: 10),
                                    Text('المجلد فارغ',
                                        style: TextStyle(color: Colors.grey)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => c.refreshCurrentDir(),
                          child: _buildFilesView(context),
                        ),
        ),

        // Clipboard paste bar
        if (c.hasClipboard && !c.isSelectionMode) _buildPasteBar(context),

        // Multi-selection action bar
        if (c.isSelectionMode) _buildSelectionActionBar(context),
      ],
    );
  }

  Widget _buildBreadcrumbBar(BuildContext context, String currentPath) {
    final storage = controller.storageInfo;
    final pctInt = storage.usedPercentInt;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final segments = currentPath
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList();

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171C24) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white10 : Colors.grey.shade200,
          ),
        ),
      ),
      child: Row(
        children: [
          // Clickable path breadcrumbs (LTR path layout like ES)
          Expanded(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: segments.length,
                separatorBuilder: (_, __) => const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 2),
                    child: Icon(Icons.chevron_right_rounded,
                        size: 16, color: Colors.grey),
                  ),
                ),
                itemBuilder: (context, idx) {
                  final segPath = '/${segments.sublist(0, idx + 1).join('/')}';
                  final isLast = idx == segments.length - 1;
                  return InkWell(
                    onTap: () {
                      if (segPath.length >= controller.rootPath.length) {
                        controller.openLocalPath(segPath);
                      } else {
                        controller.openLocalPath(controller.rootPath);
                      }
                    },
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          segments[idx],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                isLast ? FontWeight.w600 : FontWeight.normal,
                            color: isLast
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Storage usage badge (like 93% in the video!)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (pctInt >= 85 ? Colors.deepOrange : Colors.blue)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$pctInt%',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: pctInt >= 85 ? Colors.deepOrange : Colors.blue,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilesView(BuildContext context) {
    final mode = controller.viewMode;
    switch (mode) {
      case ViewMode.largeIcons:
        return _buildGrid(context, crossAxisCount: 3, iconSize: 64, fontSize: 12.5);
      case ViewMode.mediumIcons:
        return _buildGrid(context, crossAxisCount: 4, iconSize: 54, fontSize: 11.5);
      case ViewMode.smallIcons:
        return _buildGrid(context, crossAxisCount: 5, iconSize: 42, fontSize: 10.5);
      case ViewMode.largeList:
        return _buildList(context, iconSize: 50, showDetails: false, dense: false);
      case ViewMode.mediumList:
        return _buildList(context, iconSize: 40, showDetails: false, dense: true);
      case ViewMode.smallList:
        return _buildList(context, iconSize: 30, showDetails: false, dense: true);
      case ViewMode.largeDetails:
        return _buildList(context, iconSize: 48, showDetails: true, dense: false);
      case ViewMode.mediumDetails:
        return _buildList(context, iconSize: 38, showDetails: true, dense: true);
      case ViewMode.smallDetails:
        return _buildList(context, iconSize: 28, showDetails: true, dense: true);
    }
  }

  Widget _buildGrid(
    BuildContext context, {
    required int crossAxisCount,
    required double iconSize,
    required double fontSize,
  }) {
    final items = controller.currentItems;
    final primary = Theme.of(context).colorScheme.primary;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 24),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 8,
        crossAxisSpacing: 4,
        childAspectRatio: crossAxisCount >= 5 ? 0.78 : 0.84,
      ),
      itemCount: items.length,
      itemBuilder: (context, idx) {
        final item = items[idx];
        final selected = controller.selectedPaths.contains(item.path);
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _onItemTap(context, item),
          onLongPress: () => controller.toggleSelect(item.path),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            decoration: BoxDecoration(
              color: selected ? primary.withValues(alpha: 0.14) : null,
              borderRadius: BorderRadius.circular(10),
              border: selected
                  ? Border.all(color: primary.withValues(alpha: 0.6))
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    FileIconWidget(item: item, size: iconSize),
                    if (selected)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: CircleAvatar(
                          radius: 10,
                          backgroundColor: primary,
                          child: const Icon(Icons.check,
                              size: 13, color: Colors.white),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: fontSize, height: 1.18),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildList(
    BuildContext context, {
    required double iconSize,
    required bool showDetails,
    required bool dense,
  }) {
    final items = controller.currentItems;
    final primary = Theme.of(context).colorScheme.primary;
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, idx) {
        final item = items[idx];
        final selected = controller.selectedPaths.contains(item.path);
        return ListTile(
          dense: dense,
          selected: selected,
          selectedTileColor: primary.withValues(alpha: 0.12),
          leading: FileIconWidget(item: item, size: iconSize),
          title: Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: dense ? 13.5 : 15),
          ),
          subtitle: showDetails
              ? Text(
                  item.isDirectory
                      ? FormatUtils.formatDate(item.modified)
                      : '${FormatUtils.formatSize(item.size)}  •  ${FormatUtils.formatDate(item.modified)}',
                  style: const TextStyle(fontSize: 11.5),
                )
              : null,
          trailing: controller.isSelectionMode
              ? Checkbox(
                  value: selected,
                  onChanged: (_) => controller.toggleSelect(item.path),
                )
              : null,
          onTap: () => _onItemTap(context, item),
          onLongPress: () => controller.toggleSelect(item.path),
        );
      },
    );
  }

  Widget _buildPasteBar(BuildContext context) {
    final isMove = controller.clipboardOp == ClipboardOperation.cut;
    return Material(
      elevation: 6,
      color: Theme.of(context).colorScheme.primaryContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(
                isMove ? Icons.content_cut_rounded : Icons.content_copy_rounded,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${isMove ? "نقل" : "نسخ"} ${controller.clipboardPaths.length} عنصر',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                onPressed: () => controller.clearClipboard(),
                child: const Text('إلغاء'),
              ),
              const SizedBox(width: 6),
              FilledButton.icon(
                onPressed: () async {
                  await controller.pasteHere();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم اللصق بنجاح')),
                    );
                  }
                },
                icon: const Icon(Icons.paste_rounded, size: 18),
                label: const Text('لصق هنا'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionActionBar(BuildContext context) {
    final selectedList = controller.selectedPaths.toList();
    final singleItem = selectedList.length == 1
        ? controller.currentItems
            .where((e) => e.path == selectedList.first)
            .firstOrNull
        : null;

    return Material(
      elevation: 8,
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _actionBtn(Icons.content_copy_rounded, 'نسخ', () {
                controller.copySelected();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم النسخ — انتقل للمجلد واضغط لصق')),
                );
              }),
              _actionBtn(Icons.content_cut_rounded, 'قص', () {
                controller.cutSelected();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم القص — انتقل للمجلد واضغط لصق')),
                );
              }),
              _actionBtn(Icons.delete_outline_rounded, 'حذف', () {
                FileDialogs.showDeleteConfirmDialog(
                    context, controller, selectedList);
              }, color: Colors.redAccent),
              if (singleItem != null)
                _actionBtn(Icons.drive_file_rename_outline_rounded, 'تسمية', () {
                  FileDialogs.showRenameDialog(context, singleItem, () {
                    controller.clearSelection();
                    controller.refreshCurrentDir();
                  });
                }),
              _actionBtn(Icons.folder_zip_outlined, 'ضغط', () {
                FileDialogs.showCompressDialog(
                    context, controller, selectedList);
              }),
              PopupMenuButton<String>(
                icon: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.more_vert_rounded, size: 22),
                    SizedBox(height: 2),
                    Text('المزيد', style: TextStyle(fontSize: 10.5)),
                  ],
                ),
                onSelected: (val) async {
                  if (val == 'share') {
                    await NativeChannel.shareFiles(selectedList);
                    controller.clearSelection();
                  } else if (val == 'props' && singleItem != null) {
                    await FileDialogs.showPropertiesDialog(context, singleItem);
                  } else if (val == 'fav' && singleItem != null && singleItem.isDirectory) {
                    controller.toggleFavorite(singleItem.path);
                    controller.clearSelection();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            controller.isFavorite(singleItem.path)
                                ? 'تمت الإضافة للمفضلة'
                                : 'تمت الإزالة من المفضلة',
                          ),
                        ),
                      );
                    }
                  } else if (val == 'all') {
                    controller.selectAll();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'share', child: Text('مشاركة')),
                  if (singleItem != null)
                    const PopupMenuItem(value: 'props', child: Text('خصائص')),
                  if (singleItem != null && singleItem.isDirectory)
                    PopupMenuItem(
                      value: 'fav',
                      child: Text(
                        controller.isFavorite(singleItem.path)
                            ? 'إزالة من المفضلة'
                            : 'إضافة للمفضلة',
                      ),
                    ),
                  const PopupMenuItem(value: 'all', child: Text('تحديد الكل')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionBtn(
    IconData icon,
    String label,
    VoidCallback onTap, {
    Color? color,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 10.5, color: color)),
          ],
        ),
      ),
    );
  }
}
