import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/session.dart';
import '../theme.dart';
import '../utils/phone.dart';
import 'store_details_screen.dart';

/// Signed in, but this number has no store: open one, or (if Mo Tsɔmi set
/// one up for a different number) switch numbers.
class NoStoreScreen extends StatelessWidget {
  const NoStoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final text = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Sell on Mo Tsɔmi', style: text.titleMedium?.copyWith(color: AppColors.brandInk)),
                  const SizedBox(height: 4),
                  Text('Open your store', style: text.headlineMedium),
                  const SizedBox(height: 12),
                  Text(
                    '${formatGhanaPhone(session.phone)} doesn\'t have a store yet. Set one up in a few minutes: '
                    'your shop\'s name, where it is, a photo, and the dishes you sell.',
                    style: text.bodyLarge?.copyWith(color: AppColors.inkSoft, height: 1.4),
                  ),
                  const SizedBox(height: 32),
                  FilledButton(
                    key: const Key('open-store'),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const StoreDetailsScreen(creating: true)),
                    ),
                    child: const Text('Open a store'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: session.signOut, child: const Text('Use another number')),
                  const SizedBox(height: 20),
                  Text(
                    'Already agreed with Mo Tsɔmi to be listed? They may have used another number. '
                    'Sign in with that one, or tap below if they\'ve just added this one.',
                    style: text.bodySmall?.copyWith(height: 1.4),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(onPressed: session.link, child: const Text('Check again')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
