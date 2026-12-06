import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/vendor_order.dart';
import '../state/connection.dart';
import '../state/menu_state.dart';
import '../state/orders_state.dart';
import '../theme.dart';
import '../utils/error_message.dart';
import '../utils/format.dart';
import 'every_second.dart';
import 'visuals.dart';

/// Stage colours: ink for text and the band's tint behind it.
(Color, Color) stageColours(OrderStage stage) => switch (stage) {
      OrderStage.incoming => (AppColors.incoming, AppColors.incomingTint),
      OrderStage.preparing => (AppColors.preparing, AppColors.preparingTint),
      OrderStage.ready => (AppColors.ready, AppColors.readyTint),
      _ => (AppColors.closed, AppColors.closedTint),
    };

/// One order on the board, like a kitchen docket: the code and the clock
/// on a coloured band, what to make underneath.
class OrderTicket extends StatelessWidget {
  const OrderTicket({super.key, required this.order, required this.onOpen});

  final VendorOrder order;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final menu = context.watch<MenuState>();
    final (ink, tint) = stageColours(order.stage);
    final hasNotes = order.notes != null || order.activeLines.any((l) => l.note != null || l.toppings.isNotEmpty);

    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: const BorderSide(color: AppColors.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: tint,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              // Wraps the clock under the code on narrow screens or large text.
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(stageIcon(order.stage), color: ink, size: 26),
                      const SizedBox(width: 8),
                      Text(order.code,
                          style: text.titleLarge?.copyWith(color: ink, fontFeatures: const [FontFeature.tabularFigures()])),
                    ],
                  ),
                  _Clock(order: order, colour: ink),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Each dish with its photo and a big count, so the kitchen
                  // can work from the pictures.
                  for (final line in order.activeLines.take(_shownLines))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          FoodPhoto(url: menu.byId(line.foodItemId)?.imageUrl, size: 44),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 40,
                            child: Text('${line.quantity}×',
                                style: text.titleLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
                          ),
                          Expanded(
                            child: Text(
                              menu.byId(line.foodItemId)?.name ?? 'Item',
                              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (order.activeLines.length > _shownLines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8, left: 56),
                      child: Text('+ ${order.activeLines.length - _shownLines} more', style: text.bodyMedium),
                    ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(cedis(order.subtotal), style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                      PaymentTag(order: order),
                      if (hasNotes) const _Fact(icon: Icons.sticky_note_2_outlined, label: 'Notes', colour: AppColors.preparing),
                      if (order.stage == OrderStage.ready)
                        _Fact(
                          icon: Icons.two_wheeler,
                          label: order.riderAssigned ? 'Rider coming' : 'Finding a rider',
                          colour: AppColors.inkSoft,
                        ),
                    ],
                  ),
                  if (order.stage == OrderStage.preparing) ...[
                    const SizedBox(height: 12),
                    _MarkReadyButton(order: order),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _shownLines = 3;

/// A small icon with a word, for the ticket's footer.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.label, required this.colour});

  final IconData icon;
  final String label;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: colour),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colour, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _Clock extends StatelessWidget {
  const _Clock({required this.order, required this.colour});

  final VendorOrder order;
  final Color colour;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
          color: colour,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    switch (order.stage) {
      case OrderStage.incoming:
        final by = order.answerBy;
        if (by == null) return Text('New', style: style);
        return EverySecond(builder: (_, now) => Text('Answer in ${countdown(by.difference(now))}', style: style));
      case OrderStage.preparing:
        final by = order.readyBy;
        if (by == null) return const SizedBox.shrink();
        return EverySecond(builder: (_, now) {
          final late = now.isAfter(by);
          return Text(late ? 'Late · due ${clockTime(by)}' : 'Due ${clockTime(by)}', style: style);
        });
      case OrderStage.ready:
        return Text(order.readyAt == null ? 'Ready' : 'Ready ${clockTime(order.readyAt!)}', style: style);
      default:
        return const SizedBox.shrink();
    }
  }
}

class _MarkReadyButton extends StatelessWidget {
  const _MarkReadyButton({required this.order});

  final VendorOrder order;

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersState>();
    final online = context.watch<Connection>().online;
    final busy = orders.isBusy(order.id);
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColors.ready),
        onPressed: busy || !online ? null : () => markReady(context, order),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.takeout_dining),
            const SizedBox(width: 8),
            Text(busy ? 'Saving…' : 'Mark ready'),
          ],
        ),
      ),
    );
  }
}

Future<void> markReady(BuildContext context, VendorOrder order) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await context.read<OrdersState>().markReady(order.id);
    messenger.showSnackBar(SnackBar(content: Text('${order.code} is ready. The rider has been told.')));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }
}
