class RecycleItem {
  final String id;
  final String originalPath;
  final String trashedPath;
  final String name;
  final bool isDirectory;
  final int size;
  final DateTime deletedAt;

  const RecycleItem({
    required this.id,
    required this.originalPath,
    required this.trashedPath,
    required this.name,
    required this.isDirectory,
    required this.size,
    required this.deletedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'originalPath': originalPath,
        'trashedPath': trashedPath,
        'name': name,
        'isDirectory': isDirectory,
        'size': size,
        'deletedAt': deletedAt.toIso8601String(),
      };

  factory RecycleItem.fromJson(Map<String, dynamic> map) => RecycleItem(
        id: map['id'] as String,
        originalPath: map['originalPath'] as String,
        trashedPath: map['trashedPath'] as String,
        name: map['name'] as String,
        isDirectory: map['isDirectory'] as bool? ?? false,
        size: map['size'] as int? ?? 0,
        deletedAt: DateTime.tryParse(map['deletedAt'] as String? ?? '') ??
            DateTime.now(),
      );
}
