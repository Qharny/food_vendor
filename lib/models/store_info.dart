import 'opening_hours.dart';

enum StoreStatus {
  /// Being set up by the vendor; customers can't see it.
  draft,

  /// Visible to customers.
  live,

  /// Hidden by Mo Tsɔmi (or automatically, after missed orders).
  suspended,
}

class StoreInfo {
  final String id;
  final String name;
  final String category;
  final String? ownerName;
  final String? description;

  /// A landmark or area, shown to riders and customers.
  final String? location;
  final double? latitude;
  final double? longitude;
  final String? imageUrl;
  final String? storefrontImageUrl;
  final double deliveryFee;
  final double? minOrder;
  final bool isOpen;
  final StoreStatus status;

  /// New on Mo Tsɔmi: a daily order limit until the first few are delivered.
  final bool probation;
  final String? suspendedReason;

  /// Null until the vendor sets hours.
  final OpeningHours? openingHours;

  /// Mo Tsɔmi opens and closes the store at [openingHours].
  final bool autoOpen;

  const StoreInfo({
    required this.id,
    required this.name,
    required this.category,
    required this.deliveryFee,
    required this.isOpen,
    this.status = StoreStatus.live,
    this.probation = false,
    this.ownerName,
    this.description,
    this.location,
    this.latitude,
    this.longitude,
    this.imageUrl,
    this.storefrontImageUrl,
    this.minOrder,
    this.suspendedReason,
    this.openingHours,
    this.autoOpen = false,
  });

  factory StoreInfo.fromRow(Map<String, dynamic> row) => StoreInfo(
        id: row['id'] as String,
        name: row['name'] as String? ?? 'Your store',
        category: row['category'] as String? ?? '',
        ownerName: row['owner_name'] as String?,
        description: row['description'] as String?,
        location: row['location'] as String?,
        latitude: (row['latitude'] as num?)?.toDouble(),
        longitude: (row['longitude'] as num?)?.toDouble(),
        imageUrl: row['image_url'] as String?,
        storefrontImageUrl: row['storefront_image_url'] as String?,
        deliveryFee: (row['delivery_fee'] as num?)?.toDouble() ?? 0,
        minOrder: (row['min_order'] as num?)?.toDouble(),
        isOpen: row['is_open'] as bool? ?? false,
        status: switch (row['status']) {
          'draft' => StoreStatus.draft,
          'suspended' => StoreStatus.suspended,
          _ => StoreStatus.live,
        },
        probation: row['probation'] as bool? ?? false,
        suspendedReason: row['suspended_reason'] as String?,
        openingHours: OpeningHours.fromJson(row['opening_hours']),
        autoOpen: row['auto_open'] as bool? ?? false,
      );

  /// The inverse of [StoreInfo.fromRow], for the on-device cache.
  Map<String, dynamic> toRow() => {
        'id': id,
        'name': name,
        'category': category,
        'owner_name': ownerName,
        'description': description,
        'location': location,
        'latitude': latitude,
        'longitude': longitude,
        'image_url': imageUrl,
        'storefront_image_url': storefrontImageUrl,
        'delivery_fee': deliveryFee,
        'min_order': minOrder,
        'is_open': isOpen,
        'status': status.name,
        'probation': probation,
        'suspended_reason': suspendedReason,
        'opening_hours': openingHours?.toJson(),
        'auto_open': autoOpen,
      };

  bool get hasPin => latitude != null && longitude != null;

  StoreInfo copyWith({bool? isOpen}) => StoreInfo(
        id: id,
        name: name,
        category: category,
        ownerName: ownerName,
        description: description,
        location: location,
        latitude: latitude,
        longitude: longitude,
        imageUrl: imageUrl,
        storefrontImageUrl: storefrontImageUrl,
        deliveryFee: deliveryFee,
        minOrder: minOrder,
        isOpen: isOpen ?? this.isOpen,
        status: status,
        probation: probation,
        suspendedReason: suspendedReason,
        openingHours: openingHours,
        autoOpen: autoOpen,
      );
}

/// Shop types offered when opening a store.
const storeCategories = [
  'Local food',
  'Fast food',
  'Grills',
  'Pizza',
  'Bakery & pastries',
  'Drinks & juices',
  'Groceries',
  'Pharmacy',
  'Other',
];

/// Menu sections suggested when adding an item. The first few match the
/// customer app's home-screen filters, so items show up there too.
const itemSectionSuggestions = [
  'Burgers',
  'Pizza',
  'Salads',
  'Snacks',
  'Desserts',
  'Rice',
  'Soups & stews',
  'Grills',
  'Drinks',
  'Sides',
];
