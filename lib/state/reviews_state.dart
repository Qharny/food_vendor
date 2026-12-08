import 'package:flutter/foundation.dart';

import '../models/review.dart';
import '../services/local_store.dart';
import '../services/vendor_api.dart';
import '../utils/error_message.dart';

enum ReviewFilter { all, shop, dishes, low }

/// Customer reviews of the store and its dishes. Read-only: customers write
/// them in the Mo Tsɔmi app.
class ReviewsState extends ChangeNotifier {
  ReviewsState(this.api, this.storeId, {LocalStore? cache}) : cache = cache ?? LocalStore.memory() {
    _generation = this.cache.generation;
    final saved = this.cache.reviews(storeId);
    if (saved != null) {
      _reviews = saved;
      _hasData = true;
    }
  }

  final VendorApi api;
  final String storeId;
  final LocalStore cache;

  /// The cache generation this state belongs to; its saves are dropped once
  /// a sign-out has cleared the cache.
  late final int _generation;

  List<Review> _reviews = const [];
  bool _hasData = false;
  bool _fetching = false;
  String? _loadError;
  ReviewFilter _filter = ReviewFilter.all;

  List<Review> get reviews => _reviews;
  bool get hasData => _hasData;
  bool get loading => _fetching && !_hasData;
  String? get loadError => _loadError;
  ReviewFilter get filter => _filter;

  /// [itemIds]: the menu's dishes, whose reviews count as the store's.
  Future<void> load(List<String> itemIds) async {
    if (_fetching) return;
    _fetching = true;
    notifyListeners();
    try {
      _reviews = await api.fetchReviews(storeId, itemIds);
      _hasData = true;
      _loadError = null;
      cache.saveReviews(storeId, _reviews, generation: _generation);
    } catch (e) {
      _loadError = friendlyError(e);
    } finally {
      _fetching = false;
      notifyListeners();
    }
  }

  void setFilter(ReviewFilter filter) {
    _filter = filter;
    notifyListeners();
  }

  List<Review> get filtered => switch (_filter) {
    ReviewFilter.all => _reviews,
    ReviewFilter.shop => [
      for (final r in _reviews)
        if (r.foodItemId == null) r,
    ],
    ReviewFilter.dishes => [
      for (final r in _reviews)
        if (r.foodItemId != null) r,
    ],
    ReviewFilter.low => [
      for (final r in _reviews)
        if (r.stars <= 2) r,
    ],
  };

  double get average => _reviews.isEmpty ? 0 : _reviews.fold<double>(0, (s, r) => s + r.rating) / _reviews.length;

  /// How many reviews gave each number of stars, 1 to 5 (0 counts as 1).
  Map<int, int> get counts {
    final c = {for (var s = 1; s <= 5; s++) s: 0};
    for (final r in _reviews) {
      final s = r.stars < 1 ? 1 : r.stars;
      c[s] = c[s]! + 1;
    }
    return c;
  }
}
