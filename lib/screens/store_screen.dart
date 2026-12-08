import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/store_info.dart';
import '../state/menu_state.dart';
import '../state/reviews_state.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/phone.dart';
import '../widgets/open_switch.dart';
import '../widgets/photo_field.dart';
import 'hours_screen.dart';
import 'location_screen.dart';
import 'reviews_screen.dart';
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
              title: 'Mo Tsɔmi has paused your store',
              body: '${store.suspendedReason ?? 'Customers can\'t see it for now.'} '
                  'Finish any orders you still have, then call Mo Tsɔmi to get it back.',
            )
          else ...[
            const OpenSwitch(large: true),
            if (_nextChange(store) case final next?)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    const Icon(Icons.schedule, size: 20, color: AppColors.ready),
                    const SizedBox(width: 8),
                    Expanded(child: Text(next, style: text.bodyMedium?.copyWith(color: AppColors.ready))),
                  ],
                ),
              ),
          ],
          if (store.probation && store.status == StoreStatus.live) ...[
            const SizedBox(height: 12),
            const _Banner(
              colour: AppColors.preparingTint,
              title: 'New on Mo Tsɔmi',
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
          _Link(
            icon: Icons.access_time,
            label: 'Opening hours',
            detail: store.openingHours == null
                ? 'Not set. Tell customers when you open.'
                : (hoursSummary(store.openingHours!) ?? 'Closed every day'),
            onTap: () => _push(context, const HoursScreen()),
          ),
          _Link(
            icon: Icons.star_outline_rounded,
            label: 'Customer reviews',
            detail: 'What customers say about your shop and dishes',
            onTap: () => _openReviews(context),
          ),
          _Link(
            icon: Icons.edit_outlined,
            label: 'Edit shop details',
            onTap: () => _push(context, const StoreDetailsScreen()),
          ),
          _Link(
            icon: Icons.place_outlined,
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
            'Mo Tsɔmi sets the delivery fee and minimum order.',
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
              'with Mo Tsɔmi Shop showing, and the volume up.',
              style: text.bodyMedium,
            ),
          ),
          const SizedBox(height: 28),
          if (support != null) ...[
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: support)),
              icon: const Icon(Icons.call_outlined),
              label: Text('Call Mo Tsɔmi  ${formatGhanaPhone(support)}'),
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

  /// Reviews need the menu (dish names and photos) and their own state,
  /// which live under the home shell, so they're handed to the new route.
  void _openReviews(BuildContext context) {
    final menu = context.read<MenuState>();
    final reviews = context.read<ReviewsState>();
    _push(
      context,
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: menu),
          ChangeNotifierProvider.value(value: reviews),
        ],
        child: const ReviewsScreen(),
      ),
    );
  }

  /// "Closes by itself at 9:00 PM", when Mo Tsɔmi runs the store's hours.
  /// Store hours are Ghana time, which is UTC all year.
  static String? _nextChange(StoreInfo store, {DateTime? now}) {
    final hours = store.openingHours;
    if (!store.autoOpen || hours == null || store.status != StoreStatus.live) return null;
    final t = (now ?? DateTime.now()).toUtc();
    final next = hours.nextChange(DateTime(t.year, t.month, t.day, t.hour, t.minute));
    if (next == null) return null;
    final today = DateTime(t.year, t.month, t.day);
    final days = DateTime(next.at.year, next.at.month, next.at.day).difference(today).inDays;
    final when = switch (days) {
      0 => '',
      1 => ' tomorrow',
      _ => ' on ${dayNames[next.at.weekday - 1]}',
    };
    return '${next.opens ? 'Opens' : 'Closes'} by itself$when at ${minutesTime(next.at.hour * 60 + next.at.minute)}';
  }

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
  const _Link({required this.icon, required this.label, required this.onTap, this.detail});

  final IconData icon;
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
            Icon(icon, color: AppColors.brandInk, size: 26),
            const SizedBox(width: 14),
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
