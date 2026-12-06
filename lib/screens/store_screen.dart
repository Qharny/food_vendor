import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/store_info.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/phone.dart';
import '../widgets/open_switch.dart';
import '../widgets/photo_field.dart';
import 'location_screen.dart';
import 'store_details_screen.dart';

/// Open/closed, the store's details as customers see them, and sign out.
class StoreScreen extends StatelessWidget {
  const StoreScreen({super.key});

  static String? get _supportPhone {
    final value = dotenv.isInitialized ? dotenv.env['SUPPORT_PHONE']?.trim() : null;
    return value == null || value.isEmpty ? null : value;
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final store = session.store;
    final text = Theme.of(context).textTheme;
    final support = _supportPhone;
    if (store == null) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(title: const Text('Store')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (store.status == StoreStatus.suspended)
            _Banner(
              colour: AppColors.closedTint,
              title: 'FoodHub has paused your store',
              body: '${store.suspendedReason ?? 'Customers can\'t see it for now.'} '
                  'Finish any orders you still have, then call FoodHub to get it back.',
            )
          else
            const OpenSwitch(large: true),
          if (store.probation && store.status == StoreStatus.live) ...[
            const SizedBox(height: 12),
            const _Banner(
              colour: AppColors.preparingTint,
              title: 'New on FoodHub',
              body: 'You can take a limited number of orders each day for now. The limit lifts once your first '
                  'orders are delivered. Missing orders (not answering in 5 minutes) can pause your store.',
            ),
          ],
          const SizedBox(height: 28),
          Text(store.name, style: text.headlineMedium),
          if (store.category.isNotEmpty || (store.location ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [store.category, store.location ?? ''].where((s) => s.isNotEmpty).join(' · '),
                style: text.bodyLarge?.copyWith(color: AppColors.inkSoft),
              ),
            ),
          const SizedBox(height: 16),
          _Row(label: 'Delivery fee', value: cedis(store.deliveryFee)),
          if (store.minOrder != null && store.minOrder! > 0) _Row(label: 'Minimum order', value: cedis(store.minOrder!)),
          _Row(label: 'Signed in as', value: formatGhanaPhone(session.phone)),
          _Link(label: 'Edit shop details', onTap: () => _push(context, const StoreDetailsScreen())),
          _Link(
            label: store.hasPin ? 'Move map pin' : 'Pin your shop on the map',
            detail: store.location,
            onTap: () => _push(context, const LocationScreen()),
          ),
          const SizedBox(height: 20),
          PhotoField(
            label: 'Cover photo',
            hint: 'Your best dish or your shop front',
            url: store.imageUrl,
            onUploaded: (url) => session.updateStore(imageUrl: url),
          ),
          const SizedBox(height: 16),
          PhotoField(
            label: 'Shop front',
            hint: 'Helps riders spot you',
            url: store.storefrontImageUrl,
            onUploaded: (url) => session.updateStore(storefrontImageUrl: url),
          ),
          const SizedBox(height: 8),
          Text(
            'FoodHub sets the delivery fee and minimum order.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 28),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.preparingTint,
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
            child: Text(
              'New orders only ring while this app is open on screen. Keep the phone plugged in on the counter '
              'with FoodHub Vendor showing, and the volume up.',
              style: text.bodyMedium,
            ),
          ),
          const SizedBox(height: 28),
          if (support != null) ...[
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: support)),
              icon: const Icon(Icons.call_outlined),
              label: Text('Call FoodHub  ${formatGhanaPhone(support)}'),
            ),
            const SizedBox(height: 12),
          ],
          TextButton(
            onPressed: () => _signOut(context),
            style: TextButton.styleFrom(minimumSize: const Size(0, 52)),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  void _push(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  Future<void> _signOut(BuildContext context) async {
    final session = context.read<Session>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text("This phone will stop ringing for new orders until someone signs in again."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay signed in')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok == true) await session.signOut();
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.hairline))),
      child: Row(
        children: [
          Expanded(child: Text(label, style: text.bodyLarge?.copyWith(color: AppColors.inkSoft))),
          Text(value, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.label, required this.onTap, this.detail});

  final String label;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.hairline))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600, color: AppColors.brandInk)),
                  if (detail != null) Text(detail!, style: text.bodySmall),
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

class _Banner extends StatelessWidget {
  const _Banner({required this.colour, required this.title, required this.body});

  final Color colour;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.titleMedium),
          const SizedBox(height: 4),
          Text(body, style: text.bodyMedium?.copyWith(height: 1.4)),
        ],
      ),
    );
  }
}
