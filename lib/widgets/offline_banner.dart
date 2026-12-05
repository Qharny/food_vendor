import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/connection.dart';
import '../theme.dart';

/// A strip across the top while the phone has no network.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final online = context.watch<Connection>().online;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: online
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              color: AppColors.ink,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: SafeArea(
                bottom: false,
                child: Text(
                  "No internet. New orders won't arrive and buttons are paused until you're back online.",
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white),
                ),
              ),
            ),
    );
  }
}
