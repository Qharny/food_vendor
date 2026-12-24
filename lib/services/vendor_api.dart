import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/menu_item.dart';
import '../models/opening_hours.dart';
import '../models/review.dart';
import '../models/store_info.dart';
import '../models/vendor_notification.dart';
import '../models/vendor_order.dart';
import 'idempotent_rpc.dart';
import 'push_service.dart';

/// Everything the vendor app asks of Mo Tsɔmi's backend. The screens only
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

  /// Orders the rider has collected since [since], for the Sales screen.
  Future<List<VendorOrder>> fetchSales(String storeId, DateTime since);

  /// Emits whenever one of the store's orders changes, and once each time
  /// the live connection (re)opens, so the caller can refetch.
  Stream<void> watchOrders(String storeId);

  Future<void> acceptOrder(String orderId, int prepMinutes);
  Future<void> rejectOrder(String orderId, String reason);
  Future<void> markReady(String orderId);

  Future<List<MenuItem>> fetchMenu(String storeId);
  Future<MenuItem> setItem(String itemId, {double? price, bool? available});

  /// Starts a draft store for the signed-in phone and links it.
  Future<StoreInfo> createStore({
    required String name,
    required String category,
    required String ownerName,
    String? description,
  });

  /// Null keeps a value; an empty description or landmark clears it.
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
  });

  /// Publishes the draft. Throws listing what's missing.
  Future<StoreInfo> goLive();

  /// Saves the week's hours, and whether Mo Tsɔmi opens and closes the
  /// store on them.
  Future<StoreInfo> setHours(OpeningHours hours, {required bool autoOpen});

  /// Reviews of the store and of the dishes in [itemIds], newest first.
  Future<List<Review>> fetchReviews(String storeId, List<String> itemIds);

  /// Adds an item when [itemId] is null, otherwise edits it.
  Future<MenuItem> saveItem({
    String? itemId,
    String? name,
    double? price,
    String? category,
    String? description,
    String? imageUrl,
    bool? available,
  });
  Future<void> deleteItem(String itemId);

  /// Replaces the item's dietary labels ([MenuItem.dietOptions] keys).
  Future<MenuItem> setItemDiets(String itemId, Set<String> diets);

  /// Uploads a photo to the store's folder and returns its public URL.
  Future<String> uploadImage(String storeId, Uint8List bytes, String extension);

  /// The shop's own notifications, newest first.
  Future<List<VendorNotification>> fetchNotifications();

  /// Marks these notifications read.
  Future<void> markNotificationsRead(List<String> ids);

  /// Emits whenever a notification arrives or changes, and once each time
  /// the live connection (re)opens, so the caller can refetch.
  Stream<void> watchNotifications();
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
  Future<void> signOut() async {
    // While still signed in: this phone stops getting the store's notifications.
    await PushService.instance.forget();
    await _client.auth.signOut();
  }

  @override
  Future<String> linkAccount() async {
    final row = _single(await _client.rpc('link_vendor_account'));
    return row['store_id'] as String;
  }

  @override
  Future<StoreInfo> fetchStore(String storeId) async {
    final row = await _client
        .from('stores')
        .select('id, name, category, owner_name, description, location, latitude, longitude, image_url, '
            'storefront_image_url, delivery_fee, min_order, is_open, status, probation, suspended_reason, '
            'opening_hours, auto_open')
        .eq('id', storeId)
        .single();
    return StoreInfo.fromRow(row);
  }

  @override
  Future<StoreInfo> setOpen(bool open) async {
    final row = _single(await retryTransient(() => _client.rpc('vendor_set_open', params: {'p_is_open': open})));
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
  Future<List<VendorOrder>> fetchSales(String storeId, DateTime since) async {
    // The API caps a response at 1,000 rows, and a busy month can go past
    // that. Page by position in (created_at, id) order rather than by
    // offset: each page starts after the last row seen, so an order whose
    // status changes mid-fetch can't shift rows and repeat or skip one.
    // An older order collected during the fetch shows on the next one. Any
    // failed page fails the whole fetch rather than returning partial totals.
    const pageSize = 1000;
    final orders = <VendorOrder>[];
    ({String createdAt, String id})? after;
    while (true) {
      var query = _client
          .from('orders')
          .select(_orderColumns)
          .eq('store_id', storeId)
          .eq('vendor_status', 'ready')
          .inFilter('status', VendorOrder.collectedStatuses)
          .gte('created_at', since.toUtc().toIso8601String());
      if (after case final a?) {
        query = query.or('created_at.gt."${a.createdAt}",and(created_at.eq."${a.createdAt}",id.gt."${a.id}")');
      }
      final rows = await query
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .limit(pageSize);
      orders.addAll([for (final r in rows) VendorOrder.fromRow(r)]);
      if (rows.length < pageSize) return orders;
      after = (createdAt: rows.last['created_at'] as String, id: rows.last['id'] as String);
    }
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
      retryTransient(() => _client.rpc('vendor_accept_order', params: {'p_order_id': orderId, 'p_prep_minutes': prepMinutes}));

  @override
  Future<void> rejectOrder(String orderId, String reason) =>
      retryTransient(() => _client.rpc('vendor_reject_order', params: {'p_order_id': orderId, 'p_reason': reason}));

  @override
  Future<void> markReady(String orderId) =>
      retryTransient(() => _client.rpc('vendor_mark_ready', params: {'p_order_id': orderId}));

  @override
  Future<List<MenuItem>> fetchMenu(String storeId) async {
    final rows = await _client
        .from('food_items')
        .select('id, name, category, price, is_available, image_url, description, dietary_tags')
        .eq('store_id', storeId)
        .order('name');
    return [for (final r in rows) MenuItem.fromRow(r)];
  }

  @override
  Future<MenuItem> setItem(String itemId, {double? price, bool? available}) async {
    final row = _single(await retryTransient(() => _client.rpc('vendor_set_item', params: {
      'p_item_id': itemId,
      'p_price': price,
      'p_is_available': available,
    })));
    return MenuItem.fromRow(row);
  }

  @override
  Future<StoreInfo> createStore({
    required String name,
    required String category,
    required String ownerName,
    String? description,
  }) async {
    final row = _single(await idempotentRpc(_client, 'vendor_create_store', {
      'p_name': name,
      'p_category': category,
      'p_owner_name': ownerName,
      'p_description': description,
    }));
    return StoreInfo.fromRow(row);
  }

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
  }) async {
    final row = _single(await retryTransient(() => _client.rpc('vendor_update_store', params: {
      'p_name': name,
      'p_category': category,
      'p_owner_name': ownerName,
      'p_description': description,
      'p_location': location,
      'p_latitude': latitude,
      'p_longitude': longitude,
      'p_image_url': imageUrl,
      'p_storefront_image_url': storefrontImageUrl,
    })));
    return StoreInfo.fromRow(row);
  }

  @override
  Future<StoreInfo> goLive() async =>
      StoreInfo.fromRow(_single(await retryTransient(() => _client.rpc('vendor_go_live'))));

  @override
  Future<StoreInfo> setHours(OpeningHours hours, {required bool autoOpen}) async {
    final row = _single(await retryTransient(
        () => _client.rpc('vendor_set_hours', params: {'p_hours': hours.toJson(), 'p_auto_open': autoOpen})));
    return StoreInfo.fromRow(row);
  }

  @override
  Future<List<Review>> fetchReviews(String storeId, List<String> itemIds) async {
    const columns = 'id, target_type, target_id, rating, comment, images, reviewer_name, created_at';
    final queries = [
      _client.from('reviews').select(columns).eq('target_type', 'store').eq('target_id', storeId)
          .order('created_at', ascending: false).limit(200),
      if (itemIds.isNotEmpty)
        _client.from('reviews').select(columns).eq('target_type', 'food_item').inFilter('target_id', itemIds)
            .order('created_at', ascending: false).limit(300),
    ];
    final results = await Future.wait(queries);
    final reviews = [for (final rows in results) for (final r in rows) Review.fromRow(r)]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return reviews;
  }

  @override
  Future<MenuItem> saveItem({
    String? itemId,
    String? name,
    double? price,
    String? category,
    String? description,
    String? imageUrl,
    bool? available,
  }) async {
    final row = _single(await idempotentRpc(_client, 'vendor_save_item', {
      'p_item_id': itemId,
      'p_name': name,
      'p_price': price,
      'p_category': category,
      'p_description': description,
      'p_image_url': imageUrl,
      'p_is_available': available,
    }));
    return MenuItem.fromRow(row);
  }

  @override
  Future<void> deleteItem(String itemId) => _client.rpc('vendor_delete_item', params: {'p_item_id': itemId});

  @override
  Future<MenuItem> setItemDiets(String itemId, Set<String> diets) async {
    // Setting the same labels twice is harmless, so retrying is safe.
    final row = _single(await retryTransient(
        () => _client.rpc('vendor_set_item_diets', params: {'p_item_id': itemId, 'p_tags': diets.toList()})));
    return MenuItem.fromRow(row);
  }

  @override
  Future<String> uploadImage(String storeId, Uint8List bytes, String extension) async {
    final ext = extension.toLowerCase() == 'png' ? 'png' : 'jpg';
    // A new name each time: the CDN caches public URLs.
    final path = '$storeId/${DateTime.now().millisecondsSinceEpoch}.$ext';
    final bucket = _client.storage.from('store-images');
    await bucket.uploadBinary(path, bytes,
        fileOptions: FileOptions(contentType: ext == 'png' ? 'image/png' : 'image/jpeg', upsert: false));
    return bucket.getPublicUrl(path);
  }

  /// A function returning one row comes back as a map (or, from some
  /// PostgREST versions, a one-element list).
  static Map<String, dynamic> _single(dynamic result) {
    if (result is List && result.isNotEmpty) return Map<String, dynamic>.from(result.first as Map);
    if (result is Map) return Map<String, dynamic>.from(result);
    throw StateError('Unexpected response from the server.');
  }

  @override
  Future<List<VendorNotification>> fetchNotifications() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    final rows = await _client
        .from('notifications')
        .select('id, title, body, order_id, read_at, created_at')
        .eq('user_id', userId)
        // Someone who also orders as a customer keeps those out of here.
        .eq('audience', 'vendor')
        .order('created_at', ascending: false)
        .limit(100);
    return [for (final r in rows) VendorNotification.fromRow(r)];
  }

  @override
  Future<void> markNotificationsRead(List<String> ids) async {
    if (ids.isEmpty) return;
    await _client
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .inFilter('id', ids)
        .isFilter('read_at', null);
  }

  @override
  Stream<void> watchNotifications() {
    final userId = _client.auth.currentUser?.id;
    final controller = StreamController<void>();
    if (userId == null) return controller.stream;
    final channel = _client
        .channel('vendor-notifications-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: userId),
          callback: (_) => controller.add(null),
        )
        .subscribe((status, [_]) {
      if (status == RealtimeSubscribeStatus.subscribed) controller.add(null);
    });
    controller.onCancel = () => _client.removeChannel(channel);
    return controller.stream;
  }
}
