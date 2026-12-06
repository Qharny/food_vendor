import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/menu_item.dart';
import '../models/review.dart';
import '../models/store_info.dart';
import '../models/vendor_order.dart';

/// What the app keeps on the phone between launches, in SharedPreferences.
///
/// Two kinds of thing live here:
///  * a cache of the last good store, menu and order board, so the app
///    opens straight onto them (and still shows them with no network);
///  * the vendor's own choices, like the usual prep time.
///
/// The backend stays the source of truth: everything cached is replaced by
/// the next successful fetch. Unreadable entries (an older app version, a
/// half-written value) are dropped and treated as missing.
class LocalStore {
  LocalStore._(this._backend);

  /// Backed by SharedPreferences. Loads every value into memory once, so
  /// reads after this are synchronous.
  static Future<LocalStore> open() async => LocalStore._(_Prefs(await SharedPreferences.getInstance()));

  /// Keeps nothing past the process: for tests, and as the fallback if the
  /// platform store can't be opened.
  factory LocalStore.memory([Map<String, String>? values]) => LocalStore._(_Memory({...?values}));

  final _Backend _backend;

  int _generation = 0;

  /// Bumped by [clearCache]. A fetch that started before a sign-out passes
  /// the generation it started under to the save, and the save is dropped,
  /// so a late response can't bring the last shop's data back.
  int get generation => _generation;

  // Bump when a cached shape changes; older entries are then ignored.
  static const _cache = 'cache.v1.';
  static const _prefPrep = 'pref.prepMinutes';

  /// How old an order board can be and still be shown. Orders on the
  /// backend's own board only go back 12 hours.
  static const ordersMaxAge = Duration(hours: 12);

  // --- Store ---------------------------------------------------------

  /// The store last opened by [phone], if any.
  StoreInfo? store(String phone) => _read('${_cache}store.$phone', (j) => StoreInfo.fromRow(_map(j)));

  Future<void> saveStore(String phone, StoreInfo store, {int? generation}) =>
      _write('${_cache}store.$phone', store.toRow(), generation);

  // --- Menu ----------------------------------------------------------

  List<MenuItem>? menu(String storeId) =>
      _read('${_cache}menu.$storeId', (j) => [for (final r in j as List) MenuItem.fromRow(_map(r))]);

  Future<void> saveMenu(String storeId, List<MenuItem> items, {int? generation}) =>
      _write('${_cache}menu.$storeId', [for (final i in items) i.toRow()], generation);

  // --- Orders --------------------------------------------------------

  /// The last order board for the store and when it was fetched, or null
  /// if there is none or it's older than [ordersMaxAge].
  ({List<VendorOrder> orders, DateTime savedAt})? orders(String storeId, {DateTime? now}) {
    final saved = _read('${_cache}orders.$storeId', (j) {
      final m = _map(j);
      return (
        orders: [for (final r in m['orders'] as List) VendorOrder.fromRow(_map(r))],
        savedAt: DateTime.parse(m['saved_at'] as String).toLocal(),
      );
    });
    if (saved == null || (now ?? DateTime.now()).difference(saved.savedAt) > ordersMaxAge) return null;
    return saved;
  }

  Future<void> saveOrders(String storeId, List<VendorOrder> orders, {DateTime? now, int? generation}) =>
      _write('${_cache}orders.$storeId', {
        'saved_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
        'orders': [for (final o in orders) o.toRow()],
      }, generation);

  /// The last fetched sales (30 days of collected orders) and when.
  ({List<VendorOrder> orders, DateTime savedAt})? sales(String storeId) =>
      _read('${_cache}sales.$storeId', (j) {
        final m = _map(j);
        return (
          orders: [for (final r in m['orders'] as List) VendorOrder.fromRow(_map(r))],
          savedAt: DateTime.parse(m['saved_at'] as String).toLocal(),
        );
      });

  Future<void> saveSales(String storeId, List<VendorOrder> orders, {DateTime? now, int? generation}) =>
      _write('${_cache}sales.$storeId', {
        'saved_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
        'orders': [for (final o in orders) o.toRow()],
      }, generation);

  List<Review>? reviews(String storeId) =>
      _read('${_cache}reviews.$storeId', (j) => [for (final r in j as List) Review.fromRow(_map(r))]);

  Future<void> saveReviews(String storeId, List<Review> reviews, {int? generation}) =>
      _write('${_cache}reviews.$storeId', [for (final r in reviews) r.toRow(storeId)], generation);

  /// Closed orders the vendor has cleared off the board.
  Set<String> dismissed(String storeId) =>
      _read('${_cache}dismissed.$storeId', (j) => {for (final id in j as List) id as String}) ?? {};

  Future<void> saveDismissed(String storeId, Set<String> ids, {int? generation}) =>
      _write('${_cache}dismissed.$storeId', ids.toList(), generation);

  // --- Preferences ---------------------------------------------------

  /// The prep time picked last when accepting, offered first next time.
  int? get prepMinutes => int.tryParse(_backend.get(_prefPrep) ?? '');

  Future<void> setPrepMinutes(int minutes) async {
    try {
      await _backend.set(_prefPrep, '$minutes');
    } catch (_) {
      // A failed write only loses the default for the next accept.
    }
  }

  // --- Housekeeping --------------------------------------------------

  /// Forgets every cached store, menu and board: on sign-out, so the next
  /// person on this phone doesn't see the last shop's orders. Preferences
  /// stay, since they belong to the phone.
  ///
  /// Saves made under an earlier [generation] are refused from here on.
  Future<void> clearCache() async {
    _generation++;
    for (final key in _backend.keys.where((k) => k.startsWith('cache.')).toList()) {
      await _backend.remove(key);
    }
  }

  T? _read<T>(String key, T Function(Object? json) parse) {
    final raw = _backend.get(key);
    if (raw == null) return null;
    try {
      return parse(jsonDecode(raw));
    } catch (_) {
      _backend.remove(key);
      return null;
    }
  }

  Future<void> _write(String key, Object value, [int? generation]) async {
    if (generation != null && generation != _generation) return;
    try {
      await _backend.set(key, jsonEncode(value));
    } catch (_) {
      // A full or failing disk only costs the cache; the app carries on.
    }
  }

  static Map<String, dynamic> _map(Object? j) => Map<String, dynamic>.from(j as Map);
}

abstract class _Backend {
  String? get(String key);
  Future<void> set(String key, String value);
  Future<void> remove(String key);
  Iterable<String> get keys;
}

class _Prefs implements _Backend {
  _Prefs(this._prefs);
  final SharedPreferences _prefs;

  @override
  String? get(String key) => _prefs.getString(key);
  @override
  Future<void> set(String key, String value) => _prefs.setString(key, value);
  @override
  Future<void> remove(String key) => _prefs.remove(key);
  @override
  Iterable<String> get keys => _prefs.getKeys();
}

class _Memory implements _Backend {
  _Memory(this._values);
  final Map<String, String> _values;

  @override
  String? get(String key) => _values[key];
  @override
  Future<void> set(String key, String value) async => _values[key] = value;
  @override
  Future<void> remove(String key) async => _values.remove(key);
  @override
  Iterable<String> get keys => _values.keys;
}
