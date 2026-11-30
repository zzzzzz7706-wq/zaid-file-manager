import 'package:flutter/material.dart';
import '../models/file_item.dart';
import '../state/file_manager_controller.dart';

class ViewSortDialog extends StatelessWidget {
  final FileManagerController controller;

  const ViewSortDialog({super.key, required this.controller});

  static Future<void> show(
    BuildContext context,
    FileManagerController controller,
  ) {
    return showDialog(
      context: context,
      builder: (_) => ViewSortDialog(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? Colors.white60 : Colors.black54;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'عرض',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.15,
                  children: [
                    _viewOption(
                      context,
                      ViewMode.largeIcons,
                      'رموز كبيرة',
                      Icons.grid_view_rounded,
                      primary,
                      muted,
                    ),
                    _viewOption(
                      context,
                      ViewMode.mediumIcons,
                      'رموز متوسطة',
                      Icons.apps_rounded,
                      primary,
                      muted,
                    ),
                    _viewOption(
                      context,
                      ViewMode.smallIcons,
                      'رموز صغيرة',
                      Icons.view_module_rounded,
                      primary,
                      muted,
                    ),
                    _viewOption(
                      context,
                      ViewMode.largeList,
                      'قائمة كبيرة',
                      Icons.view_agenda_outlined,
                      primary,
                      muted,
                    ),
                    _viewOption(
                      context,
                      ViewMode.mediumList,
                      'قائمة متوسطة',
                      Icons.view_list_rounded,
                      primary,
                      muted,
                    ),
                    _viewOption(
                      context,
                      ViewMode.smallList,
                      'قائمة صغيرة',
                      Icons.format_list_bulleted_rounded,
                      primary,
                      muted,
                    ),
                    _viewOption(
                      context,
                      ViewMode.largeDetails,
                      'تفاصيل كبيرة',
                      Icons.table_rows_outlined,
                      primary,
                      muted,
                    ),
                    _viewOption(
                      context,
                      ViewMode.mediumDetails,
                      'تفاصيل متوسطة',
                      Icons.subject_rounded,
                      primary,
                      muted,
                    ),
                    _viewOption(
                      context,
                      ViewMode.smallDetails,
                      'تفاصيل صغيرة',
                      Icons.notes_rounded,
                      primary,
                      muted,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'فرز',
                        style: TextStyle(fontSize: 13, color: muted),
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _sortColumn(context, SortField.name, 'الاسم', primary, muted),
                    _sortColumn(context, SortField.type, 'النوع', primary, muted),
                    _sortColumn(context, SortField.size, 'الحجم', primary, muted),
                    _sortColumn(context, SortField.modified, 'تم التعديل', primary, muted),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _viewOption(
    BuildContext context,
    ViewMode mode,
    String label,
    IconData icon,
    Color primary,
    Color muted,
  ) {
    final selected = controller.viewMode == mode;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        controller.setViewMode(mode);
        Navigator.pop(context);
      },
      child: Container(
        decoration: BoxDecoration(
          color: selected ? primary.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? primary.withValues(alpha: 0.5) : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24, color: selected ? primary : muted),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                color: selected ? primary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sortColumn(
    BuildContext context,
    SortField field,
    String label,
    Color primary,
    Color muted,
  ) {
    final isAscSelected = controller.sortField == field && controller.sortAscending;
    final isDescSelected = controller.sortField == field && !controller.sortAscending;

    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          _sortButton(
            context,
            icon: Icons.arrow_upward_rounded,
            selected: isAscSelected,
            primary: primary,
            muted: muted,
            onTap: () {
              controller.setSort(field, true);
              Navigator.pop(context);
            },
          ),
          const SizedBox(height: 6),
          _sortButton(
            context,
            icon: Icons.arrow_downward_rounded,
            selected: isDescSelected,
            primary: primary,
            muted: muted,
            onTap: () {
              controller.setSort(field, false);
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  Widget _sortButton(
    BuildContext context, {
    required IconData icon,
    required bool selected,
    required Color primary,
    required Color muted,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: 56,
        height: 40,
        decoration: BoxDecoration(
          color: selected ? primary.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? primary : muted.withValues(alpha: 0.25),
          ),
        ),
        child: Icon(icon, size: 20, color: selected ? primary : muted),
      ),
    );
  }
}
