import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/review.dart';
import '../state/menu_state.dart';
import '../state/reviews_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/visuals.dart';

/// What customers say about the shop and its dishes: the average and how
/// the stars spread, then each review with its photos and the dish it's
/// about. Customers write reviews in the Mo Tsɔmi app; this is read-only.
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({super.key});

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  /// Waiting for the menu before asking for reviews.
  bool _waitingForMenu = false;

  /// The menu couldn't be loaded, so dish reviews can't be asked for.
  String? _menuError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  /// Dish reviews are looked up by the menu's item ids, so the menu has to
  /// be in first: asking with no ids would come back as shop reviews only
  /// and be saved as if that were everything.
  Future<void> _load() async {
    final menu = context.read<MenuState>();
    final reviews = context.read<ReviewsState>();
    bool menuMissing() => menu.loadError != null && menu.items.isEmpty;
    setState(() => _waitingForMenu = true);
    try {
      if (menu.loading) await _settled(menu);
      if (menuMissing()) await menu.load();
    } finally {
      if (mounted) setState(() => _waitingForMenu = false);
    }
    if (!mounted) return;
    if (menuMissing()) {
      setState(() => _menuError = menu.loadError);
      return;
    }
    setState(() => _menuError = null);
    await reviews.load([for (final i in menu.items) i.id]);
  }

  /// Completes once [menu] has finished its first load.
  static Future<void> _settled(MenuState menu) {
    final done = Completer<void>();
    void check() {
      if (!menu.loading && !done.isCompleted) {
        menu.removeListener(check);
        done.complete();
      }
    }
    menu.addListener(check);
    check();
    return done.future;
  }

  @override
  Widget build(BuildContext context) {
    final reviews = context.watch<ReviewsState>();
    final text = Theme.of(context).textTheme;
    final error = _menuError ?? reviews.loadError;

    Widget body;
    if (reviews.loading || (_waitingForMenu && !reviews.hasData)) {
      // First load, or a retry after it failed: show it's working.
      body = const Center(child: CircularProgressIndicator());
    } else if (!reviews.hasData && error == null) {
      body = const SizedBox.shrink();
    } else if (!reviews.hasData) {
      body = ListView(
        children: [
          EmptyState(
            illustration: Illustrations.reviews,
            title: "Couldn't load reviews",
            body: error,
            action: OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ),
        ],
      );
    } else if (reviews.reviews.isEmpty) {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          // Pull-to-refresh must work when the content is shorter than the screen.
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Text("Showing saved reviews. Couldn't refresh: $error", style: text.bodySmall),
              ),
            const EmptyState(
              illustration: Illustrations.reviews,
              title: 'No reviews yet',
              body: 'After a delivery, customers can rate your shop and your dishes. Their reviews show up here.',
            ),
          ],
        ),
      );
    } else {
      final list = reviews.filtered;
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Text("Showing saved reviews. Couldn't refresh: $error", style: text.bodySmall),
              ),
            const Padding(padding: EdgeInsets.fromLTRB(20, 12, 20, 0), child: _Summary()),
            const SizedBox(height: 20),
            const _Filters(),
            const SizedBox(height: 4),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                child: Text(
                  reviews.filter == ReviewFilter.low ? 'No low ratings. Keep it up.' : 'No reviews here yet.',
                  style: text.bodyLarge?.copyWith(color: AppColors.inkSoft),
                ),
              ),
            for (final r in list) _ReviewTile(key: ValueKey(r.id), review: r),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Customer reviews')),
      body: body,
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary();

  @override
  Widget build(BuildContext context) {
    final reviews = context.watch<ReviewsState>();
    final text = Theme.of(context).textTheme;
    final counts = reviews.counts;
    final total = reviews.reviews.length;
    final most = counts.values.fold<int>(0, (m, c) => c > m ? c : m);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                reviews.average.toStringAsFixed(1),
                key: const Key('review-average'),
                style: text.headlineMedium?.copyWith(fontSize: 44, height: 1),
              ),
              const SizedBox(height: 6),
              Stars(rating: reviews.average, size: 20),
              const SizedBox(height: 6),
              Text('$total ${total == 1 ? 'review' : 'reviews'}', style: text.bodyMedium),
            ],
          ),
        ),
        const SizedBox(width: 16),
        // How the stars spread: one bar per star count, longest = most common.
        Expanded(
          child: Column(
            children: [
              for (var s = 5; s >= 1; s--)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Semantics(
                    label: '$s stars: ${counts[s]}',
                    excludeSemantics: true,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 14,
                          child: Text('$s', style: text.bodyMedium, textAlign: TextAlign.right),
                        ),
                        const SizedBox(width: 2),
                        const Icon(Icons.star_rounded, size: 16, color: AppColors.star),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: most == 0 ? 0 : counts[s]! / most,
                              minHeight: 8,
                              backgroundColor: AppColors.raised,
                              color: s <= 2 ? AppColors.closed : AppColors.star,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(width: 28, child: Text('${counts[s]}', style: text.bodySmall)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters();

  @override
  Widget build(BuildContext context) {
    final reviews = context.watch<ReviewsState>();
    final low = reviews.reviews.where((r) => r.stars <= 2).length;
    Widget chip(ReviewFilter f, IconData icon, String label) => ChoiceChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      selected: reviews.filter == f,
      showCheckmark: false,
      onSelected: (_) => reviews.setFilter(f),
    );
    // Wrapped, not scrolled sideways: every filter stays in view.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          chip(ReviewFilter.all, Icons.forum_outlined, 'All'),
          chip(ReviewFilter.shop, Icons.storefront_outlined, 'Your shop'),
          chip(ReviewFilter.dishes, Icons.restaurant_outlined, 'Dishes'),
          chip(ReviewFilter.low, Icons.thumb_down_alt_outlined, low == 0 ? 'Low ratings' : 'Low ratings  $low'),
        ],
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({super.key, required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final menu = context.watch<MenuState>();
    final item = review.foodItemId == null ? null : menu.byId(review.foodItemId!);
    final initial = review.reviewerName.characters.first.toUpperCase();

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.raised,
                child: Text(initial, style: text.titleMedium?.copyWith(color: AppColors.inkSoft)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(review.reviewerName, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                    Text(ago(review.createdAt), style: text.bodySmall),
                  ],
                ),
              ),
              Stars(rating: review.rating, size: 18),
            ],
          ),
          const SizedBox(height: 10),
          // What it's about: the dish with its photo, or the shop.
          Row(
            children: [
              if (review.foodItemId == null)
                const Icon(Icons.storefront_outlined, size: 22, color: AppColors.inkSoft)
              else
                FoodPhoto(url: item?.imageUrl, size: 28, radius: 6),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  review.foodItemId == null ? 'About your shop' : (item?.name ?? 'A dish no longer on your menu'),
                  style: text.bodyMedium?.copyWith(color: AppColors.inkSoft, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (review.comment != null) ...[
            const SizedBox(height: 8),
            Text(review.comment!, style: text.bodyLarge?.copyWith(height: 1.4)),
          ],
          if (review.images.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 76,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: review.images.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => Semantics(
                  button: true,
                  label: 'Open photo ${i + 1}',
                  child: GestureDetector(
                    onTap: () => _openPhoto(context, review.images[i]),
                    child: FoodPhoto(url: review.images[i], size: 76),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _openPhoto(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain),
              ),
            ),
            SafeArea(
              child: IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Colors.white, size: 30),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
