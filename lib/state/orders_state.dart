import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/vendor_order.dart';
import '../services/local_store.dart';
import '../services/vendor_api.dart';
import '../utils/error_message.dart';

/// The store's live order board.
class OrdersState extends ChangeNotifier {
  /// Starts from the board saved last time (if under 12 hours old), so the
  /// kitchen sees its orders before the first fetch lands, or with no
  /// network at all.
  OrdersState(this.api, this.storeId, {this.pollEvery = const Duration(seconds: 45), LocalStore? cache})
      : cache = cache ?? LocalStore.memory() {
    _generation = this.cache.generation;
    final saved = this.cache.orders(storeId);
    if (saved != null) {
      _orders = saved.orders;
      _savedAt = saved.savedAt;
      _loading = false;
    }
    _dismissed.addAll(this.cache.dismissed(storeId));
  }

  final VendorApi api;
  final String storeId;
  final LocalStore cache;

  /// The cache generation this state belongs to; its saves are dropped once
  /// a sign-out has cleared the cache.
  late final int _generation;

  /// A safety net under the live connection, which can drop silently.
  final Duration pollEvery;

  List<VendorOrder> _orders = const [];
  bool _loading = true;
  String? _loadError;
  final Set<String> _busy = {};
  final Set<String> _dismissed = {};
  StreamSubscription<void>? _live;
  Timer? _poll;
  bool _refreshing = false;

  /// When the saved board on screen was fetched; null once a fetch in this
  /// session has succeeded.
  DateTime? _savedAt;
  bool _fresh = false;
  bool _refreshAgain = false;

  bool get loading => _loading;

  /// Set when the last refresh failed; the board keeps its last good data.
  String? get loadError => _loadError;

  /// Set while the board is the one saved on the phone, not yet confirmed
  /// by the server: when it was fetched.
  DateTime? get savedAt => _fresh ? null : _savedAt;

  void start() {
    refresh();
    _live = api.watchOrders(storeId).listen((_) => refresh());
    _poll = Timer.periodic(pollEvery, (_) => refresh());
  }

  Future<void> refresh() async {
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    try {
      do {
        _refreshAgain = false;
        try {
          _orders = await api.fetchOrders(storeId);
          _loadError = null;
          _fresh = true;
          _save();
        } catch (e) {
          _loadError = friendlyError(e);
        }
      } while (_refreshAgain);
    } finally {
      _refreshing = false;
      _loading = false;
      notifyListeners();
    }
  }

  /// Orders at [stage], most urgent first.
  List<VendorOrder> at(OrderStage stage) {
    final list = [for (final o in _orders) if (o.stage == stage && !_dismissed.contains(o.id)) o];
    int byTime(DateTime? a, DateTime? b) => (a ?? DateTime(2100)).compareTo(b ?? DateTime(2100));
    switch (stage) {
      case OrderStage.incoming:
        list.sort((a, b) => byTime(a.answerBy, b.answerBy));
      case OrderStage.preparing:
        list.sort((a, b) => byTime(a.readyBy, b.readyBy));
      case OrderStage.ready:
        list.sort((a, b) => byTime(a.readyAt, b.readyAt));
      default:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return list;
  }

  /// Orders the shop was dealing with that are now off: taken back by the
  /// customer or Mo Tsɔmi, or missed. Shown greyed until dismissed.
  List<VendorOrder> get closed => [...at(OrderStage.cancelled), ...at(OrderStage.missed)];

  /// True while any order is waiting for an answer: the alert rings.
  /// Never from a saved board: its incoming orders may already have been
  /// answered or timed out, and a false alarm teaches people to ignore it.
  bool get ringing => _fresh && at(OrderStage.incoming).isNotEmpty;

  VendorOrder? byId(String id) {
    for (final o in _orders) {
      if (o.id == id) return o;
    }
    return null;
  }

  bool isBusy(String orderId) => _busy.contains(orderId);

  Future<void> accept(String orderId, int prepMinutes) =>
      _act(orderId, () => api.acceptOrder(orderId, prepMinutes));

  /// Rejects the order (the backend cancels and refunds it), then switches
  /// off any items the shop has run out of. Throws if the rejection fails;
  /// returns the names of items that couldn't be switched off.
  Future<List<String>> reject(String orderId, String reason, {Map<String, String> switchOff = const {}}) async {
    final failed = <String>[];
    await _act(orderId, () async {
      await api.rejectOrder(orderId, reason);
      for (final entry in switchOff.entries) {
        try {
          await api.setItem(entry.key, available: false);
        } catch (_) {
          failed.add(entry.value);
        }
      }
    });
    return failed;
  }

  Future<void> markReady(String orderId) => _act(orderId, () => api.markReady(orderId));

  void dismiss(String orderId) {
    _dismissed.add(orderId);
    cache.saveDismissed(storeId, _dismissed, generation: _generation);
    notifyListeners();
  }

  void _save() {
    cache.saveOrders(storeId, _orders, generation: _generation);
    // Forget dismissals for orders that have left the board.
    final ids = {for (final o in _orders) o.id};
    final before = _dismissed.length;
    _dismissed.retainWhere(ids.contains);
    if (_dismissed.length != before) cache.saveDismissed(storeId, _dismissed, generation: _generation);
  }

  Future<void> _act(String orderId, Future<void> Function() action) async {
    if (_busy.contains(orderId)) return;
    _busy.add(orderId);
    notifyListeners();
    try {
      await action();
    } finally {
      _busy.remove(orderId);
      // Refetch either way: on failure the order has often moved on (the
      // customer cancelled, the timer ran out) and the board should show it.
      await refresh();
    }
  }

  @override
  void dispose() {
    _live?.cancel();
    _poll?.cancel();
    super.dispose();
  }
}
