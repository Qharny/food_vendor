import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/vendor_order.dart';
import '../state/connection.dart';
import '../state/menu_state.dart';
import '../state/orders_state.dart';
import '../theme.dart';
import '../utils/error_message.dart';
import '../utils/format.dart';
import '../widgets/every_second.dart';
import '../widgets/order_ticket.dart';
import '../widgets/visuals.dart';

const prepChoices = [10, 20, 30, 45];

/// One order: everything to make, and the one action that moves it on.
class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late int _prep;

  @override
  void initState() {
    super.initState();
    // Kitchens tend to quote the same time: start from the last one used.
    final last = context.read<OrdersState>().cache.prepMinutes;
    _prep = prepChoices.contains(last) ? last! : 20;
  }

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersState>();
    final order = orders.byId(widget.orderId);
    final text = Theme.of(context).textTheme;

    if (order == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('This order is no longer on your board.', style: text.bodyLarge),
        ),
      );
    }

    final (ink, tint) = stageColours(order.stage);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: tint,
        title: Text(order.code, style: text.titleLarge?.copyWith(color: ink)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          _StatusLine(order: order),
          const SizedBox(height: 20),
          Text('To make', style: text.titleMedium),
          const SizedBox(height: 8),
          for (final line in order.lines) _Line(line: line),
          if (order.notes != null) ...[
            const SizedBox(height: 16),
            Text('Customer note', style: text.titleMedium),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.preparingTint,
                borderRadius: BorderRadius.circular(AppRadius.control),
              ),
              child: Text(order.notes!, style: text.bodyLarge),
            ),
          ],
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 16),
          _Fact(label: 'Rider pays you at pickup', value: cedis(order.subtotal)),
          _Fact(label: 'Placed', value: '${clockTime(order.createdAt)} (${ago(order.createdAt)})'),
          if (order.stage == OrderStage.preparing || order.stage == OrderStage.ready)
            _Fact(label: 'Rider', value: order.riderAssigned ? 'Assigned and on the way' : 'Finding a rider'),
        ],
      ),
      bottomNavigationBar: _Actions(
        order: order,
        prep: _prep,
        onPrep: (m) => setState(() => _prep = m),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.order});

  final VendorOrder order;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (ink, _) = stageColours(order.stage);
    final style = text.titleLarge?.copyWith(color: ink, fontFeatures: const [FontFeature.tabularFigures()]);
    switch (order.stage) {
      case OrderStage.incoming:
        final by = order.answerBy;
        return EverySecond(builder: (_, now) {
          final left = by?.difference(now);
          return Text(
            left == null
                ? 'New order. Accept or reject it.'
                : left.isNegative
                    ? 'Time is up. This order is being cancelled.'
                    : 'Answer within ${countdown(left)} or it is cancelled.',
            style: style,
          );
        });
      case OrderStage.preparing:
        final by = order.readyBy;
        return Text(by == null ? 'Preparing' : 'Preparing. You said ready by ${clockTime(by)}.', style: style);
      case OrderStage.ready:
        return Text(
          order.riderAssigned ? 'Ready. Hand it to the Mo Tsɔmi rider.' : 'Ready. Waiting for a rider.',
          style: style,
        );
      case OrderStage.cancelled:
        return Text('Cancelled. Stop making this order.', style: style);
      case OrderStage.missed:
        return Text('Missed. Nobody answered in time and the customer was refunded.', style: style);
      case OrderStage.done:
        return Text(order.vendorStatus == 'rejected' ? 'You rejected this order.' : 'Collected by the rider.',
            style: style);
    }
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.line});

  final OrderLine line;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = context.select<MenuState, String>((m) => m.byId(line.foodItemId)?.name ?? 'Item');
    final photo = context.select<MenuState, String?>((m) => m.byId(line.foodItemId)?.imageUrl);
    final struck = line.cancelled ? const TextStyle(decoration: TextDecoration.lineThrough, color: AppColors.inkSoft) : null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FoodPhoto(url: photo, size: 64, dimmed: line.cancelled),
          const SizedBox(width: 12),
          SizedBox(
            width: 48,
            child: Text('${line.quantity}×', style: text.headlineMedium?.merge(struck)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: text.titleLarge?.merge(struck)),
                if (line.toppings.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('With ${line.toppings.join(', ')}', style: text.bodyLarge?.merge(struck)),
                  ),
                if (line.note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('“${line.note}”', style: text.bodyLarge?.copyWith(color: AppColors.preparing).merge(struck)),
                  ),
                if (line.cancelled)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('Removed from the order', style: text.bodySmall),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: text.bodyLarge?.copyWith(color: AppColors.inkSoft))),
          const SizedBox(width: 12),
          Flexible(child: Text(value, textAlign: TextAlign.right, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.order, required this.prep, required this.onPrep});

  final VendorOrder order;
  final int prep;
  final ValueChanged<int> onPrep;

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersState>();
    final online = context.watch<Connection>().online;
    final busy = orders.isBusy(order.id);
    final enabled = online && !busy;
    final text = Theme.of(context).textTheme;

    final Widget content;
    switch (order.stage) {
      case OrderStage.incoming:
        content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Ready in', style: text.bodySmall),
            const SizedBox(height: 6),
            SegmentedButton<int>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                minimumSize: const Size(0, 52),
                textStyle: text.titleMedium,
                selectedBackgroundColor: AppColors.incomingTint,
                selectedForegroundColor: AppColors.incoming,
              ),
              segments: [for (final m in prepChoices) ButtonSegment(value: m, label: Text('$m min'))],
              selected: {prep},
              onSelectionChanged: enabled ? (s) => onPrep(s.first) : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: enabled ? () => _reject(context) : null,
                    child: const Text("Can't do it"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const Key('accept-button'),
                    onPressed: enabled ? () => _accept(context) : null,
                    child: Text(busy ? 'Saving…' : 'Accept'),
                  ),
                ),
              ],
            ),
          ],
        );
      case OrderStage.preparing:
        content = FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.ready),
          onPressed: enabled ? () => markReady(context, order) : null,
          child: Text(busy ? 'Saving…' : 'Mark ready for pickup'),
        );
      default:
        return const SizedBox.shrink();
    }

    return Material(
      color: AppColors.surface,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.hairline))),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: content,
        ),
      ),
    );
  }

  Future<void> _accept(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final orders = context.read<OrdersState>();
    try {
      await orders.accept(order.id, prep);
      orders.cache.setPrepMinutes(prep);
      messenger.showSnackBar(SnackBar(content: Text('${order.code} accepted. Ready in $prep min.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _reject(BuildContext context) async {
    final orders = context.read<OrdersState>();
    final menu = context.read<MenuState>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final choice = await showModalBottomSheet<_Rejection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ChangeNotifierProvider.value(value: menu, child: _RejectSheet(order: order)),
    );
    if (choice == null) return;

    try {
      final failed = await orders.reject(order.id, choice.reason, switchOff: choice.switchOff);
      menu.markSoldOut(choice.switchOff.keys.where((id) => !failed.contains(choice.switchOff[id])));
      navigator.maybePop();
      messenger.showSnackBar(SnackBar(
        content: Text(failed.isEmpty
            ? '${order.code} rejected. The customer gets a full refund.'
            : "${order.code} rejected, but couldn't switch off ${failed.join(', ')}. Do it from Menu."),
      ));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }
}

class _Rejection {
  const _Rejection(this.reason, this.switchOff);

  final String reason;

  /// Item id to name, for items to mark sold out.
  final Map<String, String> switchOff;
}

const _reasons = [
  ('out', 'Something is sold out'),
  ('busy', 'Too busy right now'),
  ('closing', "We're closing"),
];

class _RejectSheet extends StatefulWidget {
  const _RejectSheet({required this.order});

  final VendorOrder order;

  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  String? _reason;
  final Set<String> _soldOut = {};

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final menu = context.watch<MenuState>();
    final itemIds = {for (final l in widget.order.activeLines) l.foodItemId}.toList();
    final label = _reasons.firstWhere((r) => r.$1 == _reason, orElse: () => ('', '')).$2;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Reject ${widget.order.code}?', style: text.titleLarge),
            const SizedBox(height: 4),
            Text('The customer gets a full refund. Tell them why:', style: text.bodyMedium?.copyWith(color: AppColors.inkSoft)),
            const SizedBox(height: 12),
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v),
              child: Column(
                children: [
                  for (final r in _reasons)
                    RadioListTile<String>(
                      value: r.$1,
                      title: Text(r.$2, style: text.bodyLarge),
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
            if (_reason == 'out') ...[
              const SizedBox(height: 8),
              Text('Switch off what ran out, so nobody else orders it:', style: text.bodyMedium),
              for (final id in itemIds)
                CheckboxListTile(
                  value: _soldOut.contains(id),
                  onChanged: (v) => setState(() => v == true ? _soldOut.add(id) : _soldOut.remove(id)),
                  title: Text(menu.byId(id)?.name ?? 'Item', style: text.bodyLarge),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('confirm-reject'),
              onPressed: _reason == null
                  ? null
                  : () {
                      final names = {for (final id in _soldOut) id: menu.byId(id)?.name ?? 'Item'};
                      var reason = _reason == 'out' && names.isNotEmpty ? 'Sold out: ${names.values.join(', ')}' : label;
                      // The backend takes up to 200 characters.
                      if (reason.length > 200) reason = '${reason.substring(0, 197)}...';
                      Navigator.of(context).pop(_Rejection(reason, _reason == 'out' ? names : const {}));
                    },
              child: const Text('Reject order'),
            ),
          ],
        ),
      ),
    );
  }
}
