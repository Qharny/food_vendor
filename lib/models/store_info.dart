class StoreInfo {
  final String id;
  final String name;
  final String category;
  final String? location;
  final double deliveryFee;
  final double? minOrder;
  final bool isOpen;

  const StoreInfo({
    required this.id,
    required this.name,
    required this.category,
    required this.deliveryFee,
    required this.isOpen,
    this.location,
    this.minOrder,
  });

  factory StoreInfo.fromRow(Map<String, dynamic> row) => StoreInfo(
        id: row['id'] as String,
        name: row['name'] as String? ?? 'Your store',
        category: row['category'] as String? ?? '',
        location: row['location'] as String?,
        deliveryFee: (row['delivery_fee'] as num?)?.toDouble() ?? 0,
        minOrder: (row['min_order'] as num?)?.toDouble(),
        isOpen: row['is_open'] as bool? ?? false,
      );

  StoreInfo copyWith({bool? isOpen}) => StoreInfo(
        id: id,
        name: name,
        category: category,
        location: location,
        deliveryFee: deliveryFee,
        minOrder: minOrder,
        isOpen: isOpen ?? this.isOpen,
      );
}
