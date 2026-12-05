import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/connection.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/error_message.dart';

/// Opens or closes the store for new orders. Orders already placed carry
/// on either way.
class OpenSwitch extends StatefulWidget {
  const OpenSwitch({super.key, this.large = false});

  /// The Store tab's full-width version, with an explanation.
  final bool large;

  @override
  State<OpenSwitch> createState() => _OpenSwitchState();
}

class _OpenSwitchState extends State<OpenSwitch> {
  bool _busy = false;

  Future<void> _set(bool open) async {
    final session = context.read<Session>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await session.setOpen(open);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = context.select<Session, bool>((s) => s.store?.isOpen ?? false);
    final online = context.watch<Connection>().online;
    final text = Theme.of(context).textTheme;
    final colour = open ? AppColors.ready : AppColors.closed;
    final enabled = !_busy && online;

    final toggle = Switch(
      value: open,
      onChanged: enabled ? _set : null,
      activeTrackColor: AppColors.ready,
    );

    if (!widget.large) {
      return Semantics(
        label: open ? 'Store open' : 'Store closed',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(open ? 'Open' : 'Closed', style: text.titleMedium?.copyWith(color: colour)),
            const SizedBox(width: 8),
            toggle,
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      decoration: BoxDecoration(
        color: open ? AppColors.readyTint : AppColors.closedTint,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(open ? 'Open for orders' : 'Closed', style: text.titleLarge?.copyWith(color: colour)),
                const SizedBox(height: 4),
                Text(
                  open
                      ? 'Customers can order from you now.'
                      : "Customers see you as closed and can't order. Orders already placed still need finishing.",
                  style: text.bodyMedium?.copyWith(color: AppColors.inkSoft),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Transform.scale(scale: 1.2, child: toggle),
        ],
      ),
    );
  }
}
