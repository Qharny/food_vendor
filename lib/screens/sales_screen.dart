import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../state/menu_state.dart';
import '../state/sales_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/visuals.dart';

/// What the shop has sold: one total for the period, a bar per hour or day
/// to tap through, how customers paid, and the dishes that sold most.
class SalesScreen extends StatelessWidget {
  const SalesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sales = context.watch<SalesState>();
    final text = Theme.of(context).textTheme;

    Widget body;
    if (sales.loading) {
      // First fetch, or a retry after it failed: show it's working.
      body = const Center(child: CircularProgressIndicator());
    } else if (!sales.hasData && sales.loadError == null) {
      // The tab starts a fetch when opened.
      body = const SizedBox.shrink();
    } else if (!sales.hasData) {
      body = ListView(
        children: [
          EmptyState(
            illustration: Illustrations.till,
            title: "Couldn't load your sales",
            body: sales.loadError,
            action: OutlinedButton.icon(
              onPressed: () => sales.load(force: true),
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ),
        ],
      );
    } else {
      body = RefreshIndicator(
        onRefresh: () => sales.load(force: true),
        child: ListView(
          // Pull-to-refresh must work when the content is shorter than the screen.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            const _PeriodPicker(),
            if (sales.loadError != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Saved at ${clockTime(sales.fetchedAt!)}. Couldn\'t refresh: ${sales.loadError}',
                  style: text.bodySmall,
                ),
              ),
            const SizedBox(height: 24),
            if (sales.orderCount == 0)
              EmptyState(
                illustration: Illustrations.till,
                title: switch (sales.period) {
                  SalesPeriod.today => 'No sales yet today',
                  SalesPeriod.week => 'No sales in the last 7 days',
                  SalesPeriod.month => 'No sales in the last 30 days',
                },
                body: 'An order counts here once the rider collects it from you.',
              )
            else ...[
              const _Total(),
              const SizedBox(height: 20),
              const _Chart(),
              const SizedBox(height: 32),
              const _PaymentSplit(),
              const SizedBox(height: 32),
              const _BestSellers(),
            ],
            const SizedBox(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, size: 20, color: AppColors.inkSoft),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    "Food sales from orders riders collected. Mo Tsɔmi's fees and payouts aren't included.",
                    style: text.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Sales')),
      body: body,
    );
  }
}

class _PeriodPicker extends StatelessWidget {
  const _PeriodPicker();

  @override
  Widget build(BuildContext context) {
    final sales = context.watch<SalesState>();
    return SegmentedButton<SalesPeriod>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(0, 52),
        selectedBackgroundColor: AppColors.ink,
        selectedForegroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.control)),
      ),
      segments: const [
        ButtonSegment(value: SalesPeriod.today, icon: Icon(Icons.today), label: Text('Today')),
        ButtonSegment(value: SalesPeriod.week, icon: Icon(Icons.date_range), label: Text('7 days')),
        ButtonSegment(value: SalesPeriod.month, icon: Icon(Icons.calendar_month), label: Text('30 days')),
      ],
      selected: {sales.period},
      onSelectionChanged: (s) => sales.setPeriod(s.first),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total();

  @override
  Widget build(BuildContext context) {
    final sales = context.watch<SalesState>();
    final text = Theme.of(context).textTheme;
    final count = sales.orderCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(switch (sales.period) {
          SalesPeriod.today => 'Sold today',
          SalesPeriod.week => 'Sold in the last 7 days',
          SalesPeriod.month => 'Sold in the last 30 days',
        }, style: text.bodyLarge?.copyWith(color: AppColors.inkSoft)),
        const SizedBox(height: 2),
        Text(
          cedis(sales.total),
          key: const Key('sales-total'),
          style: text.headlineMedium?.copyWith(fontSize: 40, fontFeatures: const [FontFeature.tabularFigures()]),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            const Icon(Icons.receipt_long, size: 20, color: AppColors.inkSoft),
            const SizedBox(width: 6),
            Text('$count ${count == 1 ? 'order' : 'orders'}', style: text.bodyLarge),
          ],
        ),
      ],
    );
  }
}

/// A bar per hour or day. Tapping a bar shows its amount underneath, so
/// the chart can be read without axis numbers.
class _Chart extends StatelessWidget {
  const _Chart();

  static final _day = DateFormat('EEE d MMM');
  static final _weekday = DateFormat('E');
  static final _hour = DateFormat('ha');

  @override
  Widget build(BuildContext context) {
    final sales = context.watch<SalesState>();
    final text = Theme.of(context).textTheme;
    final buckets = sales.buckets;
    final selected = sales.selectedIn(buckets);
    final top = buckets.fold<double>(0, (m, b) => b.amount > m ? b.amount : m);
    final pick = buckets[selected];
    final hourly = sales.period == SalesPeriod.today;

    String label(int i) {
      final b = buckets[i];
      return switch (sales.period) {
        SalesPeriod.today => i % 3 == 0 ? _hour.format(b.start).toLowerCase() : '',
        SalesPeriod.week => _weekday.format(b.start),
        SalesPeriod.month => i % 5 == 4 || i == buckets.length - 1 ? '${b.start.day}' : '',
      };
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 140,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < buckets.length; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == selected,
                      label:
                          '${hourly ? _hour.format(buckets[i].start) : _day.format(buckets[i].start)}: '
                          '${cedis(buckets[i].amount)}',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => sales.select(buckets[i]),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOut,
                            margin: EdgeInsets.symmetric(horizontal: buckets.length > 20 ? 1.5 : 3),
                            // Days with no sales keep a stub so the row reads as a timeline.
                            height: top == 0 ? 3 : 3 + 137 * (buckets[i].amount / top),
                            decoration: BoxDecoration(
                              color: i == selected ? AppColors.ink : AppColors.ready.withValues(alpha: 0.55),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < buckets.length; i++)
                Expanded(
                  child: Text(
                    label(i),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.visible,
                    softWrap: false,
                    style: text.bodySmall?.copyWith(
                      fontSize: 12,
                      color: i == selected ? AppColors.ink : AppColors.inkSoft,
                      fontWeight: i == selected ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(Icons.touch_app_outlined, size: 20, color: AppColors.inkSoft),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: hourly
                            ? '${_hour.format(pick.start).toLowerCase()} to ${_hour.format(pick.end).toLowerCase()}   '
                            : '${_day.format(pick.start)}   ',
                      ),
                      TextSpan(
                        text: cedis(pick.amount),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: '  ·  ${pick.orders} ${pick.orders == 1 ? 'order' : 'orders'}'),
                    ],
                  ),
                  style: text.bodyMedium,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentSplit extends StatelessWidget {
  const _PaymentSplit();

  @override
  Widget build(BuildContext context) {
    final split = context.select<SalesState, ({double cash, double paid, double unpaid})>((s) => s.split);
    final text = Theme.of(context).textTheme;
    final total = split.cash + split.paid + split.unpaid;
    // One bar, coloured by share; amounts are in pesewas so flexes are whole.
    final segments = [
      (split.paid, AppColors.ready),
      (split.cash, AppColors.caution),
      (split.unpaid, AppColors.inkSoft),
    ];

    Widget row(IconData icon, Color colour, String label, double amount) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Icon(icon, color: colour, size: 26),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: text.bodyLarge)),
          Text(cedis(amount), style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('How customers paid', style: text.titleMedium),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                if (total == 0)
                  Expanded(child: Container(color: AppColors.caution))
                else
                  for (final (amount, colour) in segments)
                    if (amount > 0)
                      Expanded(
                        flex: (amount * 100).round().clamp(1, 1 << 30),
                        child: Container(color: colour),
                      ),
              ],
            ),
          ),
        ),
        row(Icons.phone_android, AppColors.ready, 'Mobile money or card', split.paid),
        row(Icons.payments_outlined, AppColors.caution, 'Cash to the rider', split.cash),
        // Collected orders the backend hasn't marked paid: not counted as
        // money in, and shown only when there are some.
        if (split.unpaid > 0) row(Icons.hourglass_empty, AppColors.inkSoft, 'Not marked paid yet', split.unpaid),
      ],
    );
  }
}

class _BestSellers extends StatelessWidget {
  const _BestSellers();

  @override
  Widget build(BuildContext context) {
    final sales = context.watch<SalesState>();
    final menu = context.watch<MenuState>();
    final text = Theme.of(context).textTheme;
    final list = sales.bestSellers();
    if (list.isEmpty) return const SizedBox.shrink();
    final most = list.first.quantity;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Sold most', style: text.titleMedium),
        const SizedBox(height: 4),
        for (final b in list)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                FoodPhoto(url: menu.byId(b.foodItemId)?.imageUrl, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        menu.byId(b.foodItemId)?.name ?? 'No longer on your menu',
                        style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      // Length shows the count against the best seller.
                      FractionallySizedBox(
                        widthFactor: b.quantity / most,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: AppColors.brand.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  '${b.quantity}',
                  style: text.titleLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                const SizedBox(width: 4),
                Text('sold', style: text.bodySmall),
              ],
            ),
          ),
      ],
    );
  }
}
