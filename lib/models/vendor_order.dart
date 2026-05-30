class VendorOrder {
  final String id;
  final String customerName;
  final List<String> items;
  final double totalAmount;
  final String status; // 'new', 'preparing', 'ready', 'delivered', 'rejected'
  final DateTime orderTime;
  final String? customerNotes;

  VendorOrder({
    required this.id,
    required this.customerName,
    required this.items,
    required this.totalAmount,
    required this.status,
    required this.orderTime,
    this.customerNotes,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'customerName': customerName,
      'items': items,
      'totalAmount': totalAmount,
      'status': status,
      'orderTime': orderTime.toIso8601String(),
      'customerNotes': customerNotes,
    };
  }

  factory VendorOrder.fromMap(Map<String, dynamic> map) {
    return VendorOrder(
      id: map['id'],
      customerName: map['customerName'],
      items: List<String>.from(map['items']),
      totalAmount: map['totalAmount']?.toDouble() ?? 0.0,
      status: map['status'],
      orderTime: DateTime.parse(map['orderTime']),
      customerNotes: map['customerNotes'],
    );
  }
}
