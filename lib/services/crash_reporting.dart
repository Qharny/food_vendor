import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Crash reports through Sentry: uncaught Flutter and Dart errors, and
/// native Android and iOS crashes.
///
/// Off until SENTRY_DSN is set in .env, so development builds and anyone
/// without the key run exactly as before.
///
/// What a report carries: the error, its stack trace, the screens visited
/// just before (route names only), the app version and the phone model.
/// Never screenshots, IP addresses, emails or phone numbers: only the
/// signed-in account's id, so a report can be matched to a support ticket.
class CrashReporting {
  CrashReporting._();

  static bool _enabled = false;

  /// Whether reports are being sent (SENTRY_DSN is set).
  static bool get enabled => _enabled;

  /// Starts reporting, then runs [app] (which calls runApp). Without a DSN it
  /// just runs [app]. Call after .env is loaded.
  static Future<void> start(void Function() app, {required String appName}) async {
    final dsn = _env('SENTRY_DSN');
    if (dsn.isEmpty) {
      app();
      return;
    }
    _enabled = true;
    await SentryFlutter.init(
      (o) {
        o.dsn = dsn;
        o.environment = _env('SENTRY_ENVIRONMENT').isNotEmpty
            ? _env('SENTRY_ENVIRONMENT')
            : (kReleaseMode ? 'production' : 'development');
        // Errors only: no performance tracing, so the free plan lasts.
        o.tracesSampleRate = null;
        // Screens show addresses, phone numbers and orders.
        o.attachScreenshot = false;
        o.sendDefaultPii = false;
      },
      appRunner: () {
        Sentry.configureScope((scope) => scope.setTag('app', appName));
        app();
      },
    );
    _followSignIn();
  }

  /// Reports an error that was caught and handled, but shouldn't happen
  /// (a payment that couldn't be checked, say). Does nothing when off.
  static Future<void> record(Object error, [StackTrace? stackTrace]) async {
    if (!_enabled) return;
    await Sentry.captureException(error, stackTrace: stackTrace);
  }

  /// Route names for the "what happened before the crash" trail. Add to
  /// MaterialApp.navigatorObservers.
  static List<NavigatorObserver> get navigatorObservers =>
      _enabled ? [SentryNavigatorObserver()] : const [];

  static void _followSignIn() {
    void setUser(User? user) => Sentry.configureScope(
      (scope) => scope.setUser(user == null ? null : SentryUser(id: user.id)),
    );
    try {
      final auth = Supabase.instance.client.auth;
      setUser(auth.currentUser);
      auth.onAuthStateChange.listen((s) => setUser(s.session?.user));
    } catch (_) {
      // Supabase isn't set up: reports go out without an account id.
    }
  }

  static String _env(String key) =>
      dotenv.isInitialized ? (dotenv.env[key] ?? '').trim() : '';
}
