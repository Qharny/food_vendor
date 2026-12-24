/// A message to the shop: a new or cancelled order, the store being paused,
/// and so on. Some are about an order, some about the store as a whole.
class VendorNotification {
  final String id;
  final String title;
  final String body;

  /// The order it's about, if any.
  final String? orderId;
  final DateTime createdAt;
  final bool read;

  const VendorNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    this.orderId,
    this.read = false,
  });

  factory VendorNotification.fromRow(Map<String, dynamic> row) => VendorNotification(
        id: row['id'] as String,
        title: (row['title'] as String?) ?? '',
        body: (row['body'] as String?) ?? '',
        orderId: row['order_id'] as String?,
        createdAt: row['created_at'] == null ? DateTime.now() : DateTime.parse(row['created_at'] as String).toLocal(),
        read: row['read_at'] != null,
      );

  VendorNotification asRead() =>
      VendorNotification(id: id, title: title, body: body, orderId: orderId, createdAt: createdAt, read: true);
}
