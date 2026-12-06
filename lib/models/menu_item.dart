class MenuItem {
  final String id;
  final String name;
  final String category;
  final double price;
  final bool available;
  final String? imageUrl;
  final String? description;

  const MenuItem({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.available,
    this.imageUrl,
    this.description,
  });

  factory MenuItem.fromRow(Map<String, dynamic> row) {
    final category = (row['category'] as String?)?.trim();
    return MenuItem(
      id: row['id'] as String,
      name: row['name'] as String? ?? 'Item',
      category: category == null || category.isEmpty ? 'Other' : category,
      price: (row['price'] as num?)?.toDouble() ?? 0,
      available: row['is_available'] as bool? ?? true,
      imageUrl: row['image_url'] as String?,
      description: row['description'] as String?,
    );
  }

  /// The inverse of [MenuItem.fromRow], for the on-device cache.
  Map<String, dynamic> toRow() => {
        'id': id,
        'name': name,
        'category': category,
        'price': price,
        'is_available': available,
        'image_url': imageUrl,
        'description': description,
      };

  MenuItem copyWith({bool? available}) => MenuItem(
        id: id,
        name: name,
        category: category,
        price: price,
        available: available ?? this.available,
        imageUrl: imageUrl,
        description: description,
      );
}
