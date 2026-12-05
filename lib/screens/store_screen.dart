import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/session.dart';
import '../theme.dart';
import '../utils/format.dart';
import '../utils/phone.dart';
import '../widgets/open_switch.dart';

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
          const OpenSwitch(large: true),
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
          const SizedBox(height: 8),
          Text(
            'To change your name, photos, items or location, contact FoodHub.',
            style: text.bodyMedium?.copyWith(color: AppColors.inkSoft),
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
