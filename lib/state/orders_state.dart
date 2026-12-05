import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/vendor_order.dart';
import '../services/vendor_api.dart';
import '../utils/error_message.dart';

/// The store's live order board.
class OrdersState extends ChangeNotifier {
  OrdersState(this.api, this.storeId, {this.pollEvery = const Duration(seconds: 45)});

  final VendorApi api;
  final String storeId;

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
  bool _refreshAgain = false;

  bool get loading => _loading;

  /// Set when the last refresh failed; the board keeps its last good data.
  String? get loadError => _loadError;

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
  /// customer or FoodHub, or missed. Shown greyed until dismissed.
  List<VendorOrder> get closed => [...at(OrderStage.cancelled), ...at(OrderStage.missed)];

  /// True while any order is waiting for an answer: the alert rings.
  bool get ringing => at(OrderStage.incoming).isNotEmpty;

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
    notifyListeners();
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
