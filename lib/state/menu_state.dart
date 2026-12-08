import 'package:flutter/foundation.dart';

import '../models/menu_item.dart';
import '../services/local_store.dart';
import '../services/vendor_api.dart';
import '../utils/error_message.dart';

/// The store's menu: in-stock switches and prices. Adding or removing items
/// is done by Mo Tsɔmi from the admin dashboard.
class MenuState extends ChangeNotifier {
  /// Starts from the menu saved last time, if there is one, so the screen
  /// isn't empty while [load] fetches.
  MenuState(this.api, this.storeId, {LocalStore? cache}) : cache = cache ?? LocalStore.memory() {
    _generation = this.cache.generation;
    final saved = this.cache.menu(storeId);
    if (saved != null) {
      _items = saved;
      _loading = false;
    }
  }

  final VendorApi api;
  final String storeId;
  final LocalStore cache;

  /// The cache generation this state belongs to; its saves are dropped once
  /// a sign-out has cleared the cache.
  late final int _generation;

  List<MenuItem> _items = const [];
  bool _loading = true;
  String? _loadError;
  final Set<String> _busy = {};

  bool get loading => _loading;
  String? get loadError => _loadError;
  List<MenuItem> get items => _items;
  bool isBusy(String itemId) => _busy.contains(itemId);

  Future<void> load() async {
    try {
      _set(await api.fetchMenu(storeId));
      _loadError = null;
    } catch (e) {
      _loadError = friendlyError(e);
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  MenuItem? byId(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// Items by category, categories and items in alphabetical order.
  List<MapEntry<String, List<MenuItem>>> get byCategory {
    final groups = <String, List<MenuItem>>{};
    for (final item in _items) {
      groups.putIfAbsent(item.category, () => []).add(item);
    }
    final entries = groups.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
    for (final e in entries) {
      e.value.sort((a, b) => a.name.compareTo(b.name));
    }
    return entries;
  }

  int get soldOutCount => _items.where((i) => !i.available).length;

  /// Throws on failure.
  Future<void> setAvailable(String itemId, bool available) =>
      _update(itemId, () => api.setItem(itemId, available: available));

  /// Throws on failure (the backend refuses prices outside ₵0.01-₵9,999.99).
  Future<void> setPrice(String itemId, double price) => _update(itemId, () => api.setItem(itemId, price: price));

  /// Adds an item (no [itemId]) or edits one, then sets its dietary labels
  /// if [diets] differ from what it has. Throws on failure; if only the
  /// labels fail it throws [LabelsNotSaved] carrying the saved item, so a
  /// retry edits that item instead of adding it again.
  Future<MenuItem> save({
    String? itemId,
    String? name,
    double? price,
    String? category,
    String? description,
    String? imageUrl,
    bool? available,
    Set<String>? diets,
  }) async {
    var saved = await api.saveItem(
      itemId: itemId,
      name: name,
      price: price,
      category: category,
      description: description,
      imageUrl: imageUrl,
      available: available,
    );
    _put(saved);
    if (diets != null && !setEquals(diets, saved.diets)) {
      try {
        saved = await api.setItemDiets(saved.id, diets);
      } catch (e) {
        throw LabelsNotSaved(saved, e);
      }
      _put(saved);
    }
    return saved;
  }

  void _put(MenuItem item) {
    final exists = _items.any((i) => i.id == item.id);
    _set(exists ? [for (final i in _items) i.id == item.id ? item : i] : [..._items, item]);
    notifyListeners();
  }

  /// Throws on failure (for example, the item is in an unfinished order).
  Future<void> delete(String itemId) async {
    await api.deleteItem(itemId);
    _set([for (final i in _items) if (i.id != itemId) i]);
    notifyListeners();
  }

  /// Sections already used on this menu, for suggestions.
  List<String> get sections => {for (final i in _items) i.category}.toList()..sort();

  /// Items that count towards going live: in stock with a price.
  int get liveReadyCount => _items.where((i) => i.available && i.price > 0).length;

  /// Marks items sold out locally after the orders screen switched them off.
  void markSoldOut(Iterable<String> itemIds) {
    final ids = itemIds.toSet();
    _set([for (final i in _items) ids.contains(i.id) ? i.copyWith(available: false) : i]);
    notifyListeners();
  }

  /// Replaces the menu and saves it for the next launch.
  void _set(List<MenuItem> items) {
    _items = items;
    cache.saveMenu(storeId, items, generation: _generation);
  }

  Future<void> _update(String itemId, Future<MenuItem> Function() call) async {
    _busy.add(itemId);
    notifyListeners();
    try {
      final updated = await call();
      _set([for (final i in _items) i.id == itemId ? updated : i]);
    } finally {
      _busy.remove(itemId);
      notifyListeners();
    }
  }
}

/// The item saved but its dietary labels didn't.
class LabelsNotSaved implements Exception {
  LabelsNotSaved(this.item, this.cause);

  final MenuItem item;
  final Object cause;

  @override
  String toString() => 'LabelsNotSaved: $cause';
}
