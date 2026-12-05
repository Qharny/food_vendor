/// How long a shop has to answer a new order before the backend cancels it
/// and refunds the customer (expire_unanswered_vendor_orders, default 5 min).
const acceptWindow = Duration(minutes: 5);

/// The reason the backend writes when nobody answered in time.
const timeoutReason = "The shop didn't respond in time";

/// Where an order sits for the shop.
enum OrderStage {
  /// Paid (or cash) and waiting for the shop to accept or reject.
  incoming,

  /// Accepted; the kitchen is making it.
  preparing,

  /// Made and waiting at the counter for the rider.
  ready,

  /// Collected by the rider, or rejected by the shop itself. Not shown.
  done,

  /// Taken back by the customer or FoodHub after the shop saw it.
  cancelled,

  /// Cancelled because nobody answered within [acceptWindow].
  missed,
}

class OrderLine {
  final String foodItemId;
  final int quantity;
  final double unitPrice;
  final String? note;
  final List<String> toppings;
  final bool cancelled;

  const OrderLine({
    required this.foodItemId,
    required this.quantity,
    required this.unitPrice,
    this.note,
    this.toppings = const [],
    this.cancelled = false,
  });

  factory OrderLine.fromRow(Map<String, dynamic> row) {
    final toppings = row['toppings'];
    final note = (row['note'] as String?)?.trim();
    return OrderLine(
      foodItemId: row['food_item_id'] as String,
      quantity: (row['quantity'] as num?)?.toInt() ?? 1,
      unitPrice: (row['unit_price'] as num?)?.toDouble() ?? 0,
      note: note == null || note.isEmpty ? null : note,
      toppings: toppings is List
          ? [for (final t in toppings) if (t is Map && t['name'] is String) t['name'] as String]
          : const [],
      cancelled: row['cancelled'] == true,
    );
  }
}

class VendorOrder {
  final String id;
  final String status;
  final String? vendorStatus;
  final String paymentState;
  final String paymentMethod;
  final double subtotal;
  final String? notes;
  final DateTime createdAt;
  final DateTime? awaitingSince;
  final int? prepMinutes;
  final DateTime? acceptedAt;
  final DateTime? readyAt;
  final String? rejectReason;
  final bool riderAssigned;
  final List<OrderLine> lines;

  const VendorOrder({
    required this.id,
    required this.status,
    required this.vendorStatus,
    required this.paymentState,
    required this.paymentMethod,
    required this.subtotal,
    required this.createdAt,
    this.notes,
    this.awaitingSince,
    this.prepMinutes,
    this.acceptedAt,
    this.readyAt,
    this.rejectReason,
    this.riderAssigned = false,
    this.lines = const [],
  });

  factory VendorOrder.fromRow(Map<String, dynamic> row) {
    DateTime? time(String key) => row[key] == null ? null : DateTime.parse(row[key] as String).toLocal();
    final items = row['order_items'];
    final notes = (row['notes'] as String?)?.trim();
    return VendorOrder(
      id: row['id'] as String,
      status: row['status'] as String? ?? 'Pending',
      vendorStatus: row['vendor_status'] as String?,
      paymentState: row['payment_state'] as String? ?? 'unpaid',
      paymentMethod: row['payment_method'] as String? ?? '',
      subtotal: (row['subtotal'] as num?)?.toDouble() ?? 0,
      notes: notes == null || notes.isEmpty ? null : notes,
      createdAt: time('created_at') ?? DateTime.now(),
      awaitingSince: time('vendor_awaiting_since'),
      prepMinutes: (row['prep_minutes'] as num?)?.toInt(),
      acceptedAt: time('vendor_accepted_at'),
      readyAt: time('ready_at'),
      rejectReason: row['vendor_reject_reason'] as String?,
      riderAssigned: row['rider_id'] != null,
      lines: items is List
          ? [for (final i in items) OrderLine.fromRow(Map<String, dynamic>.from(i as Map))]
          : const [],
    );
  }

  /// "#A1B2C3": the last six characters, as the customer app shows it.
  String get code => '#${id.length >= 6 ? id.substring(id.length - 6) : id}'.toUpperCase();

  OrderStage get stage {
    if (status == 'Cancelled') {
      if (vendorStatus == 'rejected') {
        return rejectReason == timeoutReason ? OrderStage.missed : OrderStage.done;
      }
      return OrderStage.cancelled;
    }
    switch (vendorStatus) {
      case 'awaiting':
        return OrderStage.incoming;
      case 'accepted':
        return OrderStage.preparing;
      case 'ready':
        const collected = {'Picked Up', 'On The Way', 'Delivered'};
        return collected.contains(status) ? OrderStage.done : OrderStage.ready;
      default:
        return OrderStage.done;
    }
  }

  /// When the order cancels itself if nobody answers.
  DateTime? get answerBy => awaitingSince?.add(acceptWindow);

  /// When the shop said it would be ready.
  DateTime? get readyBy =>
      acceptedAt == null || prepMinutes == null ? null : acceptedAt!.add(Duration(minutes: prepMinutes!));

  bool get cashOnDelivery => paymentState == 'cod';

  /// Lines still being made (a rider can drop an unavailable item).
  List<OrderLine> get activeLines => [for (final l in lines) if (!l.cancelled) l];

  int get itemCount => activeLines.fold(0, (n, l) => n + l.quantity);
}
