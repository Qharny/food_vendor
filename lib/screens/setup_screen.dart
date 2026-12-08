import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/connection.dart';
import '../state/menu_state.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/error_message.dart';
import '../utils/format.dart';
import '../widgets/photo_field.dart';
import 'location_screen.dart';
import 'menu_screen.dart';
import 'store_details_screen.dart';

/// Minimum in-stock items before a store can go live. The backend checks
/// the same (app_settings store_min_items_to_go_live).
const minItemsToGoLive = 3;

/// A new store's to-do list. Customers can't see the store until every
/// step is done and the vendor taps Go live.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _goLive() async {
    final session = context.read<Session>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await session.goLive();
      messenger.showSnackBar(const SnackBar(content: Text("You're live. Customers can order from you now.")));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final store = session.store!;
    final menu = context.watch<MenuState>();
    final online = context.watch<Connection>().online;
    final text = Theme.of(context).textTheme;

    final items = menu.liveReadyCount;
    final steps = [
      _Step(
        title: 'Shop details',
        detail: '${store.name} · ${store.category}',
        done: true,
        onTap: () => _push(const StoreDetailsScreen()),
      ),
      _Step(
        title: 'Pin your shop on the map',
        detail: store.hasPin ? (store.location ?? 'Pin saved') : 'So riders can find you',
        done: store.hasPin,
        onTap: () => _push(const LocationScreen()),
      ),
      _Step(
        title: 'Add at least $minItemsToGoLive menu items',
        detail: items == 0 ? 'With prices, in stock' : '$items of $minItemsToGoLive added',
        done: items >= minItemsToGoLive,
        onTap: () => _push(MultiProvider(
          providers: [ChangeNotifierProvider.value(value: menu)],
          child: const MenuScreen(),
        )),
      ),
    ];
    final ready = steps.every((s) => s.done) && store.imageUrl != null;
    final remaining = steps.where((s) => !s.done).length + (store.imageUrl == null ? 1 : 0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Set up your store'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (_) => session.signOut(),
            itemBuilder: (_) => const [PopupMenuItem(value: 'out', child: Text('Sign out'))],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Text(store.name, style: text.headlineMedium),
          const SizedBox(height: 6),
          Text(
            ready
                ? "Everything's in place. Go live when you're ready to take orders."
                : "Customers can't see your store yet. $remaining ${remaining == 1 ? 'step' : 'steps'} to go.",
            style: text.bodyLarge?.copyWith(color: AppColors.inkSoft),
          ),
          const SizedBox(height: 20),
          PhotoField(
            label: 'Cover photo',
            hint: 'Your best dish or your shop front. This is the first thing customers see.',
            url: store.imageUrl,
            onUploaded: (url) => session.updateStore(imageUrl: url),
          ),
          const SizedBox(height: 20),
          for (final s in steps) s,
          const SizedBox(height: 20),
          PhotoField(
            label: 'Shop front (optional)',
            hint: 'A photo of the outside helps riders spot you',
            url: store.storefrontImageUrl,
            onUploaded: (url) => session.updateStore(storefrontImageUrl: url),
          ),
          const SizedBox(height: 28),
          if (_error != null) ...[
            Text(_error!, style: text.bodyMedium?.copyWith(color: AppColors.brandInk)),
            const SizedBox(height: 12),
          ],
          FilledButton(
            key: const Key('go-live'),
            onPressed: ready && online && !_busy ? _goLive : null,
            child: Text(_busy ? 'Going live…' : 'Go live'),
          ),
          const SizedBox(height: 16),
          Text(
            'Mo Tsɔmi sets your delivery fee (${cedis(store.deliveryFee)})'
            '${store.minOrder == null ? '' : ' and minimum order (${cedis(store.minOrder!)})'}. '
            "For your first few days you can take a limited number of orders each day. "
            'That limit lifts once your first orders are delivered without problems.',
            style: text.bodySmall?.copyWith(height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, required this.detail, required this.done, required this.onTap});

  final String title;
  final String detail;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.hairline))),
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: done ? AppColors.ready : AppColors.inkSoft,
              size: 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(detail, style: text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.inkSoft),
          ],
        ),
      ),
    );
  }
}
