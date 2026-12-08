import 'package:flutter/foundation.dart';

import '../models/vendor_order.dart';
import '../services/local_store.dart';
import '../services/vendor_api.dart';
import '../utils/error_message.dart';

enum SalesPeriod { today, week, month }

/// One bar on the chart: an hour (today) or a day.
class SalesBucket {
  SalesBucket(this.start, this.end);

  final DateTime start;
  final DateTime end;
  double amount = 0;
  int orders = 0;
}

/// A dish and how many were sold in the period.
typedef BestSeller = ({String foodItemId, int quantity});

/// The store's sales: food value of orders the rider collected, over the
/// last 30 days. Mo Tsɔmi's fees and payouts aren't known to the app, so
/// they aren't shown or guessed at.
class SalesState extends ChangeNotifier {
  SalesState(this.api, this.storeId, {LocalStore? cache, DateTime Function()? clock})
    : cache = cache ?? LocalStore.memory(),
      _clock = clock ?? DateTime.now {
    _generation = this.cache.generation;
    final saved = this.cache.sales(storeId);
    if (saved != null) {
      _orders = saved.orders;
      _fetchedAt = saved.savedAt;
    }
  }

  final VendorApi api;
  final String storeId;
  final LocalStore cache;
  final DateTime Function() _clock;

  /// The cache generation this state belongs to; a fetch that lands after
  /// sign-out has cleared the cache doesn't save the old shop's sales.
  late final int _generation;

  /// Sales change slowly; opening the tab again within this doesn't refetch.
  static const freshFor = Duration(minutes: 2);

  List<VendorOrder> _orders = const [];
  bool _fetching = false;
  String? _loadError;
  DateTime? _fetchedAt;
  SalesPeriod _period = SalesPeriod.today;

  /// Start of the bar the vendor picked. Kept as a time, not an index, so a
  /// refresh that adds an earlier hour doesn't move the pick.
  DateTime? _selected;

  /// Fetching with nothing to show yet.
  bool get loading => _fetching && _fetchedAt == null;

  /// Sales have been fetched at some point (now or on an earlier launch).
  bool get hasData => _fetchedAt != null;
  String? get loadError => _loadError;
  DateTime? get fetchedAt => _fetchedAt;
  SalesPeriod get period => _period;

  /// Fetches unless the last fetch was under [freshFor] ago (or [force]).
  Future<void> load({bool force = false}) async {
    final last = _fetchedAt;
    if (_fetching || (!force && _loadError == null && last != null && _clock().difference(last) < freshFor)) return;
    _fetching = true;
    notifyListeners();
    try {
      final now = _clock();
      final since = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29));
      _orders = await api.fetchSales(storeId, since);
      _fetchedAt = now;
      _loadError = null;
      cache.saveSales(storeId, _orders, now: now, generation: _generation);
    } catch (e) {
      _loadError = friendlyError(e);
    } finally {
      _fetching = false;
      notifyListeners();
    }
  }

  void setPeriod(SalesPeriod period) {
    if (period == _period) return;
    _period = period;
    _selected = null;
    notifyListeners();
  }

  /// The bar picked on the chart; the latest one until the vendor taps another.
  int get selected => selectedIn(buckets);

  /// The picked bar's index in [list], a [buckets] list the caller already
  /// holds. [buckets] reads the clock, so reading it twice in one build can
  /// give lists of different lengths at the turn of an hour.
  int selectedIn(List<SalesBucket> list) {
    final pick = _selected;
    if (pick != null) {
      final i = list.indexWhere((b) => b.start == pick);
      if (i >= 0) return i;
    }
    return list.length - 1;
  }

  void select(SalesBucket bucket) {
    _selected = bucket.start;
    notifyListeners();
  }

  DateTime get _today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  /// Start of the period shown.
  DateTime get from => switch (_period) {
    SalesPeriod.today => _today,
    SalesPeriod.week => _today.subtract(const Duration(days: 6)),
    SalesPeriod.month => _today.subtract(const Duration(days: 29)),
  };

  /// Collected orders in the period.
  List<VendorOrder> get inPeriod => [
    for (final o in _orders)
      if (!o.createdAt.isBefore(from)) o,
  ];

  double get total => inPeriod.fold(0, (sum, o) => sum + o.subtotal);
  int get orderCount => inPeriod.length;

  /// Paid by cash to the rider, paid in the app (mobile money or card), and
  /// collected but not marked paid yet.
  ({double cash, double paid, double unpaid}) get split {
    var cash = 0.0, paid = 0.0, unpaid = 0.0;
    for (final o in inPeriod) {
      switch (o.paymentState) {
        case 'cod':
          cash += o.subtotal;
        case 'paid':
          paid += o.subtotal;
        default:
          unpaid += o.subtotal;
      }
    }
    return (cash: cash, paid: paid, unpaid: unpaid);
  }

  /// The chart's bars. Today is split by hour, from 6am (or the first sale)
  /// to 10pm (or now, or the last sale); longer periods by day.
  List<SalesBucket> get buckets {
    final orders = inPeriod;
    final List<SalesBucket> list;
    if (_period == SalesPeriod.today) {
      var first = 6, last = 22;
      for (final o in orders) {
        if (o.createdAt.hour < first) first = o.createdAt.hour;
        if (o.createdAt.hour > last) last = o.createdAt.hour;
      }
      if (_clock().hour > last) last = _clock().hour;
      list = [
        for (var h = first; h <= last; h++)
          SalesBucket(
            DateTime(_today.year, _today.month, _today.day, h),
            DateTime(_today.year, _today.month, _today.day, h + 1),
          ),
      ];
    } else {
      final days = _period == SalesPeriod.week ? 7 : 30;
      list = [
        for (var d = days - 1; d >= 0; d--)
          SalesBucket(
            DateTime(_today.year, _today.month, _today.day - d),
            DateTime(_today.year, _today.month, _today.day - d + 1),
          ),
      ];
    }
    for (final o in orders) {
      for (final b in list) {
        if (!o.createdAt.isBefore(b.start) && o.createdAt.isBefore(b.end)) {
          b.amount += o.subtotal;
          b.orders++;
          break;
        }
      }
    }
    return list;
  }

  /// Dishes by number sold in the period, most first.
  List<BestSeller> bestSellers({int limit = 5}) {
    final counts = <String, int>{};
    for (final o in inPeriod) {
      for (final l in o.activeLines) {
        counts[l.foodItemId] = (counts[l.foodItemId] ?? 0) + l.quantity;
      }
    }
    final list = [for (final e in counts.entries) (foodItemId: e.key, quantity: e.value)]
      ..sort((a, b) => b.quantity.compareTo(a.quantity));
    return list.take(limit).toList();
  }
}
