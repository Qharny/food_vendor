import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/opening_hours.dart';
import '../state/connection.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/error_message.dart';
import '../utils/format.dart';

const dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Mon–Fri 8:00 AM – 9:00 PM, Sat 9:00 AM – 2:00 PM": days with the same
/// hours run together. Null when no day is open.
String? hoursSummary(OpeningHours hours) {
  final parts = <String>[];
  var d = 1;
  while (d <= 7) {
    final h = hours.on(d);
    if (h == null) {
      d++;
      continue;
    }
    var end = d;
    while (end < 7 && hours.on(end + 1) == h) {
      end++;
    }
    final days = end == d ? _shortDays[d - 1] : '${_shortDays[d - 1]}–${_shortDays[end - 1]}';
    parts.add('$days ${minutesTime(h.open)} – ${minutesTime(h.close)}');
    d = end + 1;
  }
  return parts.isEmpty ? null : parts.join(', ');
}

/// The week's opening times, with a bar per day showing when the shop is
/// open, and the choice to let Mo Tsɔmi open and close the shop on them.
class HoursScreen extends StatefulWidget {
  const HoursScreen({super.key});

  @override
  State<HoursScreen> createState() => _HoursScreenState();
}

class _HoursScreenState extends State<HoursScreen> {
  late OpeningHours _saved;
  late bool _savedAuto;
  late OpeningHours _hours;
  late bool _auto;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final store = context.read<Session>().store!;
    _saved = store.openingHours ?? const OpeningHours({});
    _savedAuto = store.autoOpen;
    _hours = store.openingHours ?? OpeningHours.starter;
    _auto = store.autoOpen;
  }

  bool get _dirty =>
      _auto != _savedAuto || [for (var d = 1; d <= 7; d++) _hours.on(d) != _saved.on(d)].any((changed) => changed);

  Future<void> _pickTime(int weekday, {required bool opening}) async {
    final day = _hours.on(weekday)!;
    final current = opening ? day.open : day.close;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
      helpText: '${dayNames[weekday - 1]}: ${opening ? 'opening time' : 'closing time'}'.toUpperCase(),
    );
    if (picked == null) return;
    final m = picked.hour * 60 + picked.minute;
    final next = opening ? DayHours(m, day.close) : DayHours(day.open, m);
    if (next.open == next.close) {
      _snack("Opening and closing times can't be the same.");
      return;
    }
    setState(() => _hours = _hours.withDay(weekday, next));
  }

  void _copyToOpenDays(int from) {
    final h = _hours.on(from);
    if (h == null) return;
    setState(() {
      for (var d = 1; d <= 7; d++) {
        if (_hours.on(d) != null) _hours = _hours.withDay(d, h);
      }
    });
    _snack('Every open day now has ${dayNames[from - 1]}\'s hours.');
  }

  Future<void> _save() async {
    if (_auto && !_hours.anyOpenDay) {
      _snack('Open at least one day, or turn off "Open and close by itself".');
      return;
    }
    // What this request carries. The controls stay usable while it runs, so
    // the draft may move on before it answers.
    final hours = _hours;
    final auto = _auto;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    try {
      await context.read<Session>().setHours(hours, autoOpen: auto);
      _saved = hours;
      _savedAuto = auto;
      // The vendor left while it was saving (and confirmed losing changes).
      if (!mounted) return;
      if (_dirty) {
        // Edited during the save: those edits aren't saved yet, so stay.
        _snack("Saved. Changes made since then aren't saved yet.");
      } else {
        _snack('Opening hours saved.');
        navigator.pop();
      }
    } catch (e) {
      if (mounted) _snack(friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<bool> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave without saving?'),
        content: const Text('Your changes to the opening hours will be lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep editing')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
        ],
      ),
    );
    return leave ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final online = context.watch<Connection>().online;
    final firstOpen = [
      for (var d = 1; d <= 7; d++)
        if (_hours.on(d) != null) d,
    ].firstOrNull;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmLeave()) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Opening hours')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            _AutoOpen(value: _auto, onChanged: (v) => setState(() => _auto = v)),
            const SizedBox(height: 20),
            const _HourScale(),
            for (var d = 1; d <= 7; d++)
              _DayRow(
                weekday: d,
                hours: _hours.on(d),
                previous: _hours.on(d == 1 ? 7 : d - 1),
                onToggle: (open) => setState(() {
                  // Reopening a day starts from the hours of another open day.
                  final like = firstOpen == null ? const DayHours(8 * 60, 21 * 60) : _hours.on(firstOpen)!;
                  _hours = _hours.withDay(d, open ? like : null);
                }),
                onOpenTime: () => _pickTime(d, opening: true),
                onCloseTime: () => _pickTime(d, opening: false),
              ),
            if (firstOpen != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _copyToOpenDays(firstOpen),
                  icon: const Icon(Icons.content_copy_outlined),
                  label: Text('Use ${dayNames[firstOpen - 1]}\'s hours for every open day'),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, size: 20, color: AppColors.inkSoft),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Customers see these hours on your shop page. Times are Ghana time.',
                    style: text.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.hairline)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: FilledButton.icon(
              onPressed: !_dirty || _saving || !online ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(
                _saving
                    ? 'Saving…'
                    : online
                    ? 'Save hours'
                    : 'Offline: can\'t save',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AutoOpen extends StatelessWidget {
  const _AutoOpen({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: value ? AppColors.readyTint : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: value ? AppColors.ready.withValues(alpha: 0.4) : AppColors.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            children: [
              Icon(Icons.schedule, size: 32, color: value ? AppColors.ready : AppColors.inkSoft),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Open and close by itself', style: text.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Mo Tsɔmi opens your shop at opening time and closes it at closing time, even with this '
                      'phone off. You can still open or close early yourself.',
                      style: text.bodyMedium?.copyWith(color: AppColors.inkSoft, height: 1.35),
                    ),
                  ],
                ),
              ),
              Switch(
                key: const Key('auto-open'),
                value: value,
                activeTrackColor: AppColors.ready,
                onChanged: onChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Labels over the day bars: 6am, noon, 6pm.
class _HourScale extends StatelessWidget {
  const _HourScale();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 12);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: LayoutBuilder(
        builder: (context, size) {
          Widget at(double fraction, String label) => Positioned(
            left: size.maxWidth * fraction - 20,
            width: 40,
            child: Text(label, style: style, textAlign: TextAlign.center),
          );
          return SizedBox(height: 16, child: Stack(children: [at(0.25, '6am'), at(0.5, 'noon'), at(0.75, '6pm')]));
        },
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.weekday,
    required this.hours,
    required this.previous,
    required this.onToggle,
    required this.onOpenTime,
    required this.onCloseTime,
  });

  final int weekday;
  final DayHours? hours;

  /// The day before, whose overnight hours run into this one.
  final DayHours? previous;
  final ValueChanged<bool> onToggle;
  final VoidCallback onOpenTime;
  final VoidCallback onCloseTime;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final h = hours;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DayBar(hours: h, previous: previous),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  dayNames[weekday - 1],
                  style: text.titleMedium?.copyWith(color: h == null ? AppColors.inkSoft : AppColors.ink),
                ),
              ),
              Text(h == null ? 'Closed' : 'Open', style: text.bodyMedium?.copyWith(color: AppColors.inkSoft)),
              const SizedBox(width: 4),
              Semantics(
                label: '${dayNames[weekday - 1]} ${h == null ? 'closed' : 'open'}',
                child: Switch(
                  key: Key('day-$weekday'),
                  value: h != null,
                  activeTrackColor: AppColors.ready,
                  onChanged: onToggle,
                ),
              ),
            ],
          ),
          if (h != null)
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _TimeButton(icon: Icons.wb_sunny_outlined, label: 'Opens', minutes: h.open, onTap: onOpenTime),
                _TimeButton(icon: Icons.bedtime_outlined, label: 'Closes', minutes: h.close, onTap: onCloseTime),
                if (h.overnight) Text('next day', style: text.bodySmall),
              ],
            ),
        ],
      ),
    );
  }
}

/// The day as a bar from midnight to midnight, filled where the shop is
/// open. An overnight span fills to the end and its tail shows on the
/// next day's bar.
class _DayBar extends StatelessWidget {
  const _DayBar({required this.hours, required this.previous});

  final DayHours? hours;
  final DayHours? previous;

  @override
  Widget build(BuildContext context) {
    final h = hours;
    const day = 24 * 60;
    final p = previous;
    final spans = <(int, int)>[
      if (p != null && p.overnight) (0, p.close),
      if (h != null && !h.overnight) (h.open, h.close),
      if (h != null && h.overnight) (h.open, day),
    ];
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          height: 10,
          child: LayoutBuilder(
            builder: (context, size) {
              final w = size.maxWidth;
              return Stack(
                children: [
                  Container(color: AppColors.raised),
                  for (final q in [0.25, 0.5, 0.75])
                    Positioned(
                      left: w * q,
                      top: 0,
                      bottom: 0,
                      child: Container(width: 1, color: AppColors.hairline),
                    ),
                  for (final (from, to) in spans)
                    Positioned(
                      left: w * from / day,
                      width: w * (to - from) / day,
                      top: 0,
                      bottom: 0,
                      child: Container(color: AppColors.ready),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TimeButton extends StatelessWidget {
  const _TimeButton({required this.icon, required this.label, required this.minutes, required this.onTap});

  final IconData icon;
  final String label;
  final int minutes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: AppColors.inkSoft),
          const SizedBox(width: 8),
          Text('$label ', style: text.bodyMedium?.copyWith(color: AppColors.inkSoft)),
          Text(minutesTime(minutes), style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
