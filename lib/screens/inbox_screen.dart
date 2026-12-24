import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/vendor_notification.dart';
import '../state/inbox_state.dart';
import '../state/orders_state.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../widgets/visuals.dart';
import 'orders_screen.dart';

/// Opens a notification where it leads: its order while that's on the
/// board, or else the notification itself in full. Marks it read.
void openNotification(BuildContext context, VendorNotification n) {
  context.read<InboxState>().markRead(n.id);
  final orderId = n.orderId;
  if (orderId != null && context.read<OrdersState>().byId(orderId) != null) {
    openOrder(context, orderId);
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => NotificationDetailScreen(
        notification: n,
        note: orderId != null ? 'This order is no longer on your board.' : null,
      ),
    ),
  );
}

/// Everything Mo Tsɔmi has told the shop: new and cancelled orders, the
/// store being paused or closed.
class InboxScreen extends StatelessWidget {
  const InboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final inbox = context.watch<InboxState>();
    final text = Theme.of(context).textTheme;

    Widget body;
    if (inbox.loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (!inbox.hasData) {
      body = ListView(
        children: [
          EmptyState(
            illustration: Illustrations.bell,
            title: "Couldn't load notifications",
            body: inbox.loadError,
            action: OutlinedButton.icon(
              onPressed: inbox.load,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ),
        ],
      );
    } else if (inbox.items.isEmpty) {
      body = RefreshIndicator(
        onRefresh: inbox.load,
        child: ListView(
          // Pull-to-refresh must work when the content is shorter than the screen.
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            EmptyState(
              illustration: Illustrations.bell,
              title: 'No notifications yet',
              body: 'New and cancelled orders, and news about your store, show up here.',
            ),
          ],
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: inbox.load,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: inbox.items.length + (inbox.loadError != null ? 1 : 0),
          separatorBuilder: (_, _) => const Divider(height: 1, indent: 20, endIndent: 20),
          itemBuilder: (context, i) {
            if (inbox.loadError != null) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Text("Couldn't refresh: ${inbox.loadError}", style: text.bodySmall),
                );
              }
              i -= 1;
            }
            return _Row(notification: inbox.items[i]);
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (inbox.unreadCount > 0)
            TextButton(onPressed: inbox.markAllRead, child: const Text('Mark all read')),
          const SizedBox(width: 8),
        ],
      ),
      body: body,
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.notification});

  final VendorNotification notification;

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => openNotification(context, n),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.title,
                    style: text.titleMedium?.copyWith(fontWeight: n.read ? FontWeight.w600 : FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    n.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(color: AppColors.inkSoft, height: 1.4),
                  ),
                  const SizedBox(height: 6),
                  Text(ago(n.createdAt), style: text.bodySmall),
                ],
              ),
            ),
            if (!n.read)
              Semantics(
                label: 'Unread',
                child: Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(top: 8, left: 12),
                  decoration: const BoxDecoration(color: AppColors.brand, shape: BoxShape.circle),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One notification read in full: when it came and everything it says.
class NotificationDetailScreen extends StatelessWidget {
  const NotificationDetailScreen({super.key, required this.notification, this.note});

  final VendorNotification notification;

  /// Why it didn't open the order, if it's about one.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Notification')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          Text(DateFormat('EEE d MMM, h:mm a').format(n.createdAt.toLocal()), style: text.bodySmall),
          const SizedBox(height: 10),
          Text(n.title, style: text.headlineMedium?.copyWith(fontSize: 26)),
          const SizedBox(height: 14),
          SelectableText(n.body, style: text.bodyLarge?.copyWith(height: 1.55)),
          if (note != null) ...[
            const SizedBox(height: 24),
            Text(note!, style: text.bodyMedium?.copyWith(color: AppColors.inkSoft)),
          ],
        ],
      ),
    );
  }
}
