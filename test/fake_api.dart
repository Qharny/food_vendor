import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:food_vendor/models/menu_item.dart';
import 'package:food_vendor/models/store_info.dart';
import 'package:food_vendor/models/vendor_order.dart';
import 'package:food_vendor/services/order_alert.dart';
import 'package:food_vendor/services/vendor_api.dart';

/// An in-memory backend that follows the real RPCs' rules closely enough
/// for the screens: accept/reject only while awaiting, ready only once
/// accepted, prices 0.01 to 9,999.99.
class FakeVendorApi implements VendorApi {
  FakeVendorApi({
    this.signedInAs,
    this.storeIdForPhone = const {'+233241234567': 'store-1'},
    List<Map<String, dynamic>>? orders,
    List<MenuItem>? menu,
  })  : orders = orders ?? [],
        menu = menu ?? [];

  String? signedInAs;
  final Map<String, String> storeIdForPhone;
  final List<Map<String, dynamic>> orders;
  List<MenuItem> menu;
  StoreInfo store = const StoreInfo(id: 'store-1', name: 'Auntie Ama Chop Bar', category: 'Local', deliveryFee: 10, isOpen: true);

  final calls = <String>[];
  Object? failNext;
  final _auth = StreamController<bool>.broadcast();
  final _changes = StreamController<void>.broadcast();

  void pushChange() => _changes.add(null);

  Future<T> _call<T>(String name, T Function() body) async {
    calls.add(name);
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
    return body();
  }

  Map<String, dynamic> _order(String id) => orders.firstWhere((o) => o['id'] == id);

  @override
  bool get signedIn => signedInAs != null;

  @override
  String? get phone => signedInAs;

  @override
  Stream<bool> get signedInChanges => _auth.stream;

  @override
  Future<void> sendCode(String phone) => _call('sendCode:$phone', () {});

  @override
  Future<void> verifyCode(String phone, String code) => _call('verifyCode', () {
        if (code != '123456') throw const AuthException('Token has expired or is invalid');
        signedInAs = phone;
        _auth.add(true);
      });

  @override
  Future<void> signOut() => _call('signOut', () {
        signedInAs = null;
        _auth.add(false);
      });

  @override
  Future<String> linkAccount() => _call('linkAccount', () {
        final id = storeIdForPhone[signedInAs];
        if (id == null) throw PostgrestException(message: "This number isn't linked to a store yet. Ask FoodHub to add it.");
        return id;
      });

  @override
  Future<StoreInfo> fetchStore(String storeId) => _call('fetchStore', () => store);

  @override
  Future<StoreInfo> setOpen(bool open) => _call('setOpen:$open', () => store = store.copyWith(isOpen: open));

  @override
  Future<List<VendorOrder>> fetchOrders(String storeId) =>
      _call('fetchOrders', () => [for (final o in orders) VendorOrder.fromRow(o)]);

  @override
  Stream<void> watchOrders(String storeId) => _changes.stream;

  @override
  Future<void> acceptOrder(String orderId, int prepMinutes) => _call('accept:$orderId:$prepMinutes', () {
        final o = _order(orderId);
        if (o['vendor_status'] != 'awaiting') throw PostgrestException(message: "This order can't be accepted any more.");
        o['vendor_status'] = 'accepted';
        o['prep_minutes'] = prepMinutes;
        o['vendor_accepted_at'] = DateTime.now().toUtc().toIso8601String();
      });

  @override
  Future<void> rejectOrder(String orderId, String reason) => _call('reject:$orderId:$reason', () {
        final o = _order(orderId);
        if (o['vendor_status'] != 'awaiting') throw PostgrestException(message: "This order can't be rejected any more.");
        o['vendor_status'] = 'rejected';
        o['status'] = 'Cancelled';
        o['vendor_reject_reason'] = reason;
      });

  @override
  Future<void> markReady(String orderId) => _call('ready:$orderId', () {
        final o = _order(orderId);
        if (o['vendor_status'] != 'accepted') throw PostgrestException(message: 'Accept the order first.');
        o['vendor_status'] = 'ready';
        o['ready_at'] = DateTime.now().toUtc().toIso8601String();
      });

  @override
  Future<List<MenuItem>> fetchMenu(String storeId) => _call('fetchMenu', () => menu);

  @override
  Future<MenuItem> setItem(String itemId, {double? price, bool? available}) =>
      _call('setItem:$itemId:${price ?? '-'}:${available ?? '-'}', () {
        if (price != null && (price <= 0 || price >= 10000)) {
          throw PostgrestException(message: 'Enter a price between ₵0.01 and ₵9,999.99.');
        }
        final i = menu.firstWhere((m) => m.id == itemId);
        final updated = MenuItem(
          id: i.id,
          name: i.name,
          category: i.category,
          price: price ?? i.price,
          available: available ?? i.available,
        );
        menu = [for (final m in menu) m.id == itemId ? updated : m];
        return updated;
      });
}

/// Records ringing instead of playing sound.
class FakeAlert implements OrderAlert {
  bool _ringing = false;
  int starts = 0;

  @override
  bool get ringing => _ringing;

  @override
  Future<void> start() async {
    if (_ringing) return;
    _ringing = true;
    starts++;
  }

  @override
  Future<void> stop() async => _ringing = false;

  @override
  Future<void> dispose() async {}
}

Map<String, dynamic> orderRow({
  required String id,
  String status = 'Pending',
  String? vendorStatus = 'awaiting',
  DateTime? awaitingSince,
  DateTime? createdAt,
  String? riderId,
  String? reason,
  int? prep,
  DateTime? acceptedAt,
  List<Map<String, dynamic>>? items,
  String? notes,
}) {
  final now = DateTime.now().toUtc();
  return {
    'id': id,
    'status': status,
    'vendor_status': vendorStatus,
    'payment_state': 'paid',
    'payment_method': 'momo',
    'subtotal': 55.0,
    'notes': notes,
    'created_at': (createdAt ?? now).toIso8601String(),
    'vendor_awaiting_since': vendorStatus == 'awaiting' ? (awaitingSince ?? now).toIso8601String() : null,
    'prep_minutes': prep,
    'vendor_accepted_at': acceptedAt?.toIso8601String(),
    'ready_at': null,
    'vendor_reject_reason': reason,
    'rider_id': riderId,
    'order_items': items ??
        [
          {'food_item_id': 'jollof', 'quantity': 2, 'unit_price': 25.0, 'note': 'Extra pepper', 'toppings': [], 'cancelled': false},
          {'food_item_id': 'kelewele', 'quantity': 1, 'unit_price': 5.0, 'note': null, 'toppings': [
            {'id': 't1', 'name': 'Groundnuts', 'price': 2}
          ], 'cancelled': false},
        ],
  };
}

const sampleMenu = [
  MenuItem(id: 'jollof', name: 'Jollof rice', category: 'Rice', price: 25, available: true),
  MenuItem(id: 'kelewele', name: 'Kelewele', category: 'Sides', price: 5, available: true),
  MenuItem(id: 'waakye', name: 'Waakye', category: 'Rice', price: 30, available: false),
];
