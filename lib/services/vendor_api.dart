import 'dart:async';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/menu_item.dart';
import '../models/store_info.dart';
import '../models/vendor_order.dart';

/// Everything the vendor app asks of FoodHub's backend. The screens only
/// see this interface, so tests can swap in a fake.
abstract class VendorApi {
  bool get signedIn;
  String? get phone;

  /// Emits when the user signs in or out (not on token refreshes).
  Stream<bool> get signedInChanges;

  /// Texts a sign-in code. Vendors are invited by phone number, so the
  /// account is created on first sign-in; [linkAccount] then decides
  /// whether that number runs a store.
  Future<void> sendCode(String phone);
  Future<void> verifyCode(String phone, String code);
  Future<void> signOut();

  /// Links the signed-in phone to the store an admin set up for it and
  /// returns the store id. Throws with a readable message when the number
  /// isn't linked to any store.
  Future<String> linkAccount();
  Future<StoreInfo> fetchStore(String storeId);
  Future<StoreInfo> setOpen(bool open);

  /// Orders for the store from the last 12 hours that involve the shop.
  /// The backend only returns orders that are paid or cash on delivery.
  Future<List<VendorOrder>> fetchOrders(String storeId);

  /// Emits whenever one of the store's orders changes, and once each time
  /// the live connection (re)opens, so the caller can refetch.
  Stream<void> watchOrders(String storeId);

  Future<void> acceptOrder(String orderId, int prepMinutes);
  Future<void> rejectOrder(String orderId, String reason);
  Future<void> markReady(String orderId);

  Future<List<MenuItem>> fetchMenu(String storeId);
  Future<MenuItem> setItem(String itemId, {double? price, bool? available});
}

class SupabaseVendorApi implements VendorApi {
  SupabaseVendorApi(this._client);

  final SupabaseClient _client;

  static Future<SupabaseVendorApi> connect() async {
    await dotenv.load();
    final url = dotenv.env['SUPABASE_URL'];
    final key = dotenv.env['SUPABASE_ANON_KEY'];
    if (url == null || url.isEmpty || key == null || key.isEmpty) {
      throw StateError('Missing SUPABASE_URL / SUPABASE_ANON_KEY. Copy .env.example to .env and fill them in.');
    }
    await Supabase.initialize(url: url, anonKey: key);
    return SupabaseVendorApi(Supabase.instance.client);
  }

  // The columns the app needs. The customer's address and contact details
  // are deliberately not fetched: the shop only makes the food.
  static const _orderColumns = 'id, status, vendor_status, payment_state, payment_method, subtotal, '
      'notes, created_at, vendor_awaiting_since, prep_minutes, vendor_accepted_at, ready_at, '
      'vendor_reject_reason, rider_id, '
      'order_items(food_item_id, quantity, unit_price, note, toppings, cancelled)';

  @override
  bool get signedIn => _client.auth.currentSession != null;

  @override
  String? get phone => _client.auth.currentUser?.phone;

  @override
  Stream<bool> get signedInChanges =>
      _client.auth.onAuthStateChange.map((s) => s.session != null).distinct();

  @override
  Future<void> sendCode(String phone) => _client.auth.signInWithOtp(phone: phone, shouldCreateUser: true);

  @override
  Future<void> verifyCode(String phone, String code) =>
      _client.auth.verifyOTP(phone: phone, token: code, type: OtpType.sms);

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<String> linkAccount() async {
    final row = _single(await _client.rpc('link_vendor_account'));
    return row['store_id'] as String;
  }

  @override
  Future<StoreInfo> fetchStore(String storeId) async {
    final row = await _client
        .from('stores')
        .select('id, name, category, location, delivery_fee, min_order, is_open')
        .eq('id', storeId)
        .single();
    return StoreInfo.fromRow(row);
  }

  @override
  Future<StoreInfo> setOpen(bool open) async {
    final row = _single(await _client.rpc('vendor_set_open', params: {'p_is_open': open}));
    return StoreInfo.fromRow(row);
  }

  @override
  Future<List<VendorOrder>> fetchOrders(String storeId) async {
    final since = DateTime.now().toUtc().subtract(const Duration(hours: 12)).toIso8601String();
    final rows = await _client
        .from('orders')
        .select(_orderColumns)
        .eq('store_id', storeId)
        .not('vendor_status', 'is', null)
        .gte('created_at', since)
        .order('created_at');
    return [for (final r in rows) VendorOrder.fromRow(r)];
  }

  @override
  Stream<void> watchOrders(String storeId) {
    final controller = StreamController<void>();
    final channel = _client
        .channel('vendor-orders-$storeId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'store_id', value: storeId),
          callback: (_) => controller.add(null),
        )
        .subscribe((status, [_]) {
      // Refetch after every (re)connect to catch anything missed offline.
      if (status == RealtimeSubscribeStatus.subscribed) controller.add(null);
    });
    controller.onCancel = () => _client.removeChannel(channel);
    return controller.stream;
  }

  @override
  Future<void> acceptOrder(String orderId, int prepMinutes) =>
      _client.rpc('vendor_accept_order', params: {'p_order_id': orderId, 'p_prep_minutes': prepMinutes});

  @override
  Future<void> rejectOrder(String orderId, String reason) =>
      _client.rpc('vendor_reject_order', params: {'p_order_id': orderId, 'p_reason': reason});

  @override
  Future<void> markReady(String orderId) => _client.rpc('vendor_mark_ready', params: {'p_order_id': orderId});

  @override
  Future<List<MenuItem>> fetchMenu(String storeId) async {
    final rows = await _client
        .from('food_items')
        .select('id, name, category, price, is_available, image_url')
        .eq('store_id', storeId)
        .order('name');
    return [for (final r in rows) MenuItem.fromRow(r)];
  }

  @override
  Future<MenuItem> setItem(String itemId, {double? price, bool? available}) async {
    final row = _single(await _client.rpc('vendor_set_item', params: {
      'p_item_id': itemId,
      'p_price': price,
      'p_is_available': available,
    }));
    return MenuItem.fromRow(row);
  }

  /// A function returning one row comes back as a map (or, from some
  /// PostgREST versions, a one-element list).
  static Map<String, dynamic> _single(dynamic result) {
    if (result is List && result.isNotEmpty) return Map<String, dynamic>.from(result.first as Map);
    if (result is Map) return Map<String, dynamic>.from(result);
    throw StateError('Unexpected response from the server.');
  }
}
