import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/vendor_order.dart';
import '../state/inbox_state.dart';
import '../state/menu_state.dart';
import '../state/orders_state.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/open_switch.dart';
import '../widgets/order_ticket.dart';
import '../widgets/visuals.dart';
import 'inbox_screen.dart';
import 'order_detail_screen.dart';

/// Stage, tab title, and the empty column's drawing, headline and hint.
const _columns = [
  (
    OrderStage.incoming,
    'New',
    (Illustrations.bell, 'No new orders', 'When one comes in, this phone rings until you answer it.'),
  ),
  (
    OrderStage.preparing,
    'Preparing',
    (Illustrations.pot, 'Nothing in the kitchen', 'Accepted orders wait here until you mark them ready.'),
  ),
  (
    OrderStage.ready,
    'Ready',
    (Illustrations.bag, 'Nothing waiting for pickup', 'Ready orders stay here until the rider collects them.'),
  ),
];

/// The order board. Phones get one tab per stage; tablets and wider
/// screens see all three stages side by side, like a kitchen rail.
class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersState>();
    final store = context.select<Session, String>((s) => s.store?.name ?? 'Orders');
    final isOpen = context.select<Session, bool>((s) => s.store?.isOpen ?? false);

    return DefaultTabController(
      length: _columns.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(store, overflow: TextOverflow.ellipsis),
          actions: const [_InboxButton(), OpenSwitch(), SizedBox(width: 8)],
        ),
        body: LayoutBuilder(builder: (context, size) {
          final wide = size.maxWidth >= 900;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isOpen) const _Notice(text: "You're closed. Customers can't place new orders until you open."),
              if (orders.loadError != null && !orders.loading)
                _Notice(
                  text: orders.savedAt == null
                      ? "Couldn't refresh orders: ${orders.loadError}"
                      : 'Showing orders saved at ${clockTime(orders.savedAt!)}. '
                          "They may have changed. Couldn't refresh: ${orders.loadError}",
                  onRetry: orders.refresh,
                ),
              for (final o in orders.closed) _ClosedOrder(order: o),
              if (!wide)
                TabBar(
                  labelStyle: Theme.of(context).textTheme.titleMedium,
                  unselectedLabelColor: AppColors.inkSoft,
                  tabs: [
                    for (final c in _columns)
                      Tab(
                        height: 64,
                        icon: Icon(stageIcon(c.$1), color: stageColours(c.$1).$1),
                        text: _label(c.$2, orders.at(c.$1).length),
                      ),
                  ],
                ),
              Expanded(
                child: orders.loading
                    ? const Center(child: CircularProgressIndicator())
                    : wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final c in _columns)
                                Expanded(child: _Column(stage: c.$1, title: c.$2, empty: c.$3, showTitle: true)),
                            ],
                          )
                        : TabBarView(
                            children: [for (final c in _columns) _Column(stage: c.$1, title: c.$2, empty: c.$3)],
                          ),
              ),
            ],
          );
        }),
      ),
    );
  }

  static String _label(String title, int count) => count == 0 ? title : '$title  $count';
}

class _Column extends StatelessWidget {
  const _Column({required this.stage, required this.title, required this.empty, this.showTitle = false});

  final OrderStage stage;
  final String title;
  final (String, String, String) empty;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final orders = context.watch<OrdersState>();
    final list = orders.at(stage);
    final text = Theme.of(context).textTheme;
    final (ink, _) = stageColours(stage);

    return RefreshIndicator(
      onRefresh: orders.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (showTitle)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Icon(stageIcon(stage), color: ink),
                  const SizedBox(width: 8),
                  Text('$title  ${list.length}', style: text.titleMedium?.copyWith(color: ink)),
                ],
              ),
            ),
          if (list.isEmpty) EmptyState(illustration: empty.$1, title: empty.$2, body: empty.$3),
          for (final o in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OrderTicket(
                key: ValueKey(o.id),
                order: o,
                onOpen: () => openOrder(context, o.id),
              ),
            ),
        ],
      ),
    );
  }
}

void openOrder(BuildContext context, String orderId) {
  final orders = context.read<OrdersState>();
  final menu = context.read<MenuState>();
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: orders),
        ChangeNotifierProvider.value(value: menu),
      ],
      child: OrderDetailScreen(orderId: orderId),
    ),
  ));
}

/// An order the shop had seen that's now off. It stays at the top, greyed,
/// until someone dismisses it, so nobody keeps cooking a cancelled order.
class _ClosedOrder extends StatelessWidget {
  const _ClosedOrder({required this.order});

  final VendorOrder order;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final missed = order.stage == OrderStage.missed;
    return Container(
      color: AppColors.closedTint,
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: '${order.code} ', style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(
                  text: missed
                      ? 'was missed: nobody answered in 5 minutes, so the customer was refunded.'
                      : 'was cancelled. Stop making it.',
                ),
              ]),
              style: text.bodyMedium?.copyWith(color: AppColors.ink),
            ),
          ),
          TextButton(
            onPressed: () => context.read<OrdersState>().dismiss(order.id),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.preparingTint,
      padding: EdgeInsets.fromLTRB(16, 10, onRetry == null ? 16 : 4, 10),
      child: Row(
        children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
          if (onRetry != null) TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

/// The bell: opens the shop's notifications, with how many are unread.
class _InboxButton extends StatelessWidget {
  const _InboxButton();

  @override
  Widget build(BuildContext context) {
    final unread = context.select<InboxState, int>((i) => i.unreadCount);
    return IconButton(
      tooltip: unread == 0 ? 'Notifications' : 'Notifications, $unread unread',
      onPressed: () => _openInbox(context),
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: AppColors.brandInk,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

/// The inbox sits above the shell's providers, so it takes along what it
/// needs to open an order.
void _openInbox(BuildContext context) {
  final inbox = context.read<InboxState>();
  final orders = context.read<OrdersState>();
  final menu = context.read<MenuState>();
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: inbox),
        ChangeNotifierProvider.value(value: orders),
        ChangeNotifierProvider.value(value: menu),
      ],
      child: const InboxScreen(),
    ),
  ));
}
