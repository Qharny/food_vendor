import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:food_vendor/models/menu_item.dart';
import 'package:food_vendor/models/opening_hours.dart';
import 'package:food_vendor/models/review.dart';
import 'package:food_vendor/models/store_info.dart';
import 'package:food_vendor/models/vendor_notification.dart';
import 'package:food_vendor/models/vendor_order.dart';
import 'package:food_vendor/services/order_alert.dart';
import 'package:food_vendor/services/vendor_api.dart';

/// An in-memory backend that follows the real RPCs' rules closely enough
/// for the screens: accept/reject only while awaiting, ready only once
/// accepted, prices 0.01 to 9,999.99.
class FakeVendorApi implements VendorApi {
  FakeVendorApi({
    this.signedInAs,
    Map<String, String>? storeIdForPhone,
    List<Map<String, dynamic>>? orders,
    List<MenuItem>? menu,
  })  : storeIdForPhone = storeIdForPhone ?? {'+233241234567': 'store-1'},
        orders = orders ?? [],
        menu = menu ?? [];

  String? signedInAs;
  final Map<String, String> storeIdForPhone;
  final List<Map<String, dynamic>> orders;
  List<MenuItem> menu;
  List<Review> reviews = [];
  StoreInfo store = const StoreInfo(id: 'store-1', name: 'Auntie Ama Chop Bar', category: 'Local', deliveryFee: 10, isOpen: true);

  int _ids = 0;
  final calls = <String>[];
  Object? failNext;

  /// Fails the next setItemDiets only (the item save before it succeeds).
  Object? failNextDiets;
  final _auth = StreamController<bool>.broadcast();
  final _changes = StreamController<void>.broadcast();

  void pushChange() => _changes.add(null);

  List<VendorNotification> notifications = [];
  final _inbox = StreamController<void>.broadcast();

  /// Delivers a notification the way the live connection would.
  void pushNotification(VendorNotification n) {
    notifications = [n, ...notifications];
    _inbox.add(null);
  }

  /// Calls named here wait for their completer before answering, to test
  /// what happens when something else runs while a request is in flight.
  final holds = <String, Completer<void>>{};

  Future<T> _call<T>(String name, T Function() body) async {
    calls.add(name);
    final hold = holds[name];
    if (hold != null) await hold.future;
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
    return body();
  }

  Map<String, dynamic> _order(String id) => orders.firstWhere((o) => o['id'] == id);

  @override
  Future<List<VendorOrder>> fetchSales(String storeId, DateTime since) => _call('fetchSales', () => [
        for (final r in orders)
          if (VendorOrder.fromRow(r) case final o when o.collected && !o.createdAt.isBefore(since)) o,
      ]);

  @override
  Future<StoreInfo> setHours(OpeningHours hours, {required bool autoOpen}) => _call('setHours', () {
        if (autoOpen && !hours.anyOpenDay) {
          throw const PostgrestException(message: 'Open at least one day to open and close automatically.');
        }
        store = StoreInfo.fromRow({...store.toRow(), 'opening_hours': hours.toJson(), 'auto_open': autoOpen});
        return store;
      });

  @override
  Future<List<Review>> fetchReviews(String storeId, List<String> itemIds) => _call('fetchReviews', () => [
        for (final r in reviews)
          if (r.foodItemId == null || itemIds.contains(r.foodItemId)) r,
      ]);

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
        if (id == null) throw const PostgrestException(message: "This number doesn't have a store on Mo Tsɔmi yet.", code: 'FH404');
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
      _call('setItem:$itemId:${price ?? '-'}:${available ?? '-'}', () => _editItem(itemId, price: price, available: available));

  MenuItem _editItem(String itemId, {String? name, double? price, String? category, String? imageUrl, bool? available}) {
        if (price != null && (price <= 0 || price >= 10000)) {
          throw PostgrestException(message: 'Enter a price between ₵0.01 and ₵9,999.99.');
        }
        final i = menu.firstWhere((m) => m.id == itemId, orElse: () => throw PostgrestException(message: "That item isn't on your menu."));
        final updated = MenuItem(
          id: i.id,
          name: name ?? i.name,
          category: category ?? i.category,
          price: price ?? i.price,
          available: available ?? i.available,
          imageUrl: imageUrl ?? i.imageUrl,
          description: i.description,
          diets: i.diets,
        );
        menu = [for (final m in menu) m.id == itemId ? updated : m];
        return updated;
  }

  @override
  Future<StoreInfo> createStore({required String name, required String category, required String ownerName, String? description}) =>
      _call('createStore:$name:$category:$ownerName', () {
        if (name.trim().length < 2) throw PostgrestException(message: 'Give your shop a name (2 to 60 characters).');
        storeIdForPhone[signedInAs!] = 'new-store';
        return store = StoreInfo(
          id: 'new-store',
          name: name.trim(),
          category: category,
          ownerName: ownerName,
          description: description,
          deliveryFee: 10,
          minOrder: 15,
          isOpen: false,
          status: StoreStatus.draft,
          probation: true,
        );
      });

  @override
  Future<StoreInfo> updateStore({
    String? name,
    String? category,
    String? ownerName,
    String? description,
    String? location,
    double? latitude,
    double? longitude,
    String? imageUrl,
    String? storefrontImageUrl,
  }) =>
      _call('updateStore', () => store = StoreInfo(
            id: store.id,
            name: name ?? store.name,
            category: category ?? store.category,
            ownerName: ownerName ?? store.ownerName,
            description: description == null ? store.description : (description.isEmpty ? null : description),
            location: location == null ? store.location : (location.isEmpty ? null : location),
            latitude: latitude ?? store.latitude,
            longitude: longitude ?? store.longitude,
            imageUrl: imageUrl ?? store.imageUrl,
            storefrontImageUrl: storefrontImageUrl ?? store.storefrontImageUrl,
            deliveryFee: store.deliveryFee,
            minOrder: store.minOrder,
            isOpen: store.isOpen,
            status: store.status,
            probation: store.probation,
          ));

  @override
  Future<StoreInfo> goLive() => _call('goLive', () {
        final missing = [
          if (!store.hasPin) 'a map pin',
          if (store.imageUrl == null) 'a cover photo',
          if (menu.where((m) => m.available).length < 3) 'menu items',
        ];
        if (missing.isNotEmpty) throw PostgrestException(message: 'Before you go live, add ${missing.join(', ')}.');
        return store = StoreInfo(
          id: store.id,
          name: store.name,
          category: store.category,
          latitude: store.latitude,
          longitude: store.longitude,
          imageUrl: store.imageUrl,
          deliveryFee: store.deliveryFee,
          isOpen: true,
          status: StoreStatus.live,
          probation: true,
        );
      });

  @override
  Future<MenuItem> saveItem({
    String? itemId,
    String? name,
    double? price,
    String? category,
    String? description,
    String? imageUrl,
    bool? available,
  }) =>
      _call('saveItem:${itemId ?? 'new'}:${name ?? '-'}:${price ?? '-'}:${category ?? '-'}', () {
        if (itemId != null) {
          return _editItem(itemId, name: name, price: price, category: category, imageUrl: imageUrl, available: available);
        }
        if (name == null || price == null || category == null) {
          throw PostgrestException(message: 'A new item needs a name, a price and a section.');
        }
        final item = MenuItem(id: nextId('item'), name: name, category: category, price: price, available: available ?? true, imageUrl: imageUrl);
        menu = [...menu, item];
        return item;
      });

  @override
  Future<MenuItem> setItemDiets(String itemId, Set<String> diets) => _call('setItemDiets:$itemId:${diets.join(',')}', () {
        final f = failNextDiets;
        if (f != null) {
          failNextDiets = null;
          throw f;
        }
        final old = menu.firstWhere((m) => m.id == itemId);
        final item = MenuItem(
          id: old.id,
          name: old.name,
          category: old.category,
          price: old.price,
          available: old.available,
          imageUrl: old.imageUrl,
          description: old.description,
          diets: {...diets, if (diets.contains('vegan')) 'vegetarian'},
        );
        menu = [for (final m in menu) m.id == itemId ? item : m];
        return item;
      });

  @override
  Future<void> deleteItem(String itemId) => _call('deleteItem:$itemId', () {
        menu = [for (final m in menu) if (m.id != itemId) m];
      });

  @override
  Future<String> uploadImage(String storeId, Uint8List bytes, String extension) =>
      _call('upload:$storeId', () => 'https://x.supabase.co/storage/v1/object/public/store-images/$storeId/${nextId('photo')}.$extension');

  @override
  Future<List<VendorNotification>> fetchNotifications() =>
      _call('fetchNotifications', () => List.of(notifications));

  @override
  Future<void> markNotificationsRead(List<String> ids) => _call('markNotificationsRead', () {
        notifications = [for (final n in notifications) ids.contains(n.id) ? n.asRead() : n];
      });

  @override
  Stream<void> watchNotifications() => _inbox.stream;
}

extension on FakeVendorApi {
  String nextId(String prefix) => '$prefix-${++_ids}';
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
