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

/// Stage colours: ink for text and the band's tint behind it.
(Color, Color) stageColours(OrderStage stage) => switch (stage) {
      OrderStage.incoming => (AppColors.incoming, AppColors.incomingTint),
      OrderStage.preparing => (AppColors.preparing, AppColors.preparingTint),
      OrderStage.ready => (AppColors.ready, AppColors.readyTint),
      _ => (AppColors.closed, AppColors.closedTint),
    };

/// "2× Jollof rice, 1× Kelewele"
String itemSummary(VendorOrder order, MenuState menu) => [
      for (final l in order.activeLines) '${l.quantity}× ${menu.byId(l.foodItemId)?.name ?? 'Item'}',
    ].join(', ');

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
                  Text(order.code, style: text.titleLarge?.copyWith(color: ink, fontFeatures: const [FontFeature.tabularFigures()])),
                  _Clock(order: order, colour: ink),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    itemSummary(order, menu),
                    style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600, height: 1.3),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      '${order.itemCount} ${order.itemCount == 1 ? 'item' : 'items'}',
                      cedis(order.subtotal),
                      if (hasNotes) 'Has notes',
                      if (order.stage == OrderStage.ready) order.riderAssigned ? 'Rider coming' : 'Finding a rider',
                    ].join('  ·  '),
                    style: text.bodySmall,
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
        child: Text(busy ? 'Saving…' : 'Mark ready'),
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
