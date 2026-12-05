import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns a caught error into a sentence safe to show at the counter.
///
/// The backend's own refusals ("This order can't be rejected any more.")
/// are written for people and pass through. Network failures and raw
/// database text are replaced with something the vendor can act on.
String friendlyError(Object error) {
  final raw = switch (error) {
    AuthException e => e.message,
    PostgrestException e => e.message,
    _ => error.toString(),
  };
  final lower = raw.toLowerCase();

  const offline = [
    'socketexception',
    'failed host lookup',
    'connection refused',
    'connection reset',
    'connection closed',
    'network is unreachable',
    'clientexception',
    'timeoutexception',
    'connection timed out',
  ];
  if (offline.any(lower.contains)) {
    return 'No internet connection. Check your data or Wi-Fi and try again.';
  }

  final technical = lower.contains('exception') ||
      lower.contains('sqlstate') ||
      lower.contains('violates') ||
      lower.contains('relation ') ||
      lower.contains('column ') ||
      raw.length > 160;
  if (raw.isEmpty || technical) return 'Something went wrong. Please try again.';
  return raw;
}
