import 'dart:async';

import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get supabase => Supabase.instance.client;

/// Phone notifications while the app is closed or in the background
/// (Firebase Cloud Messaging). Every notification the server writes for
/// this vendor in the vendor app is also sent to their phone by the
/// send-push edge function.
///
/// Off, without any error, until these are in .env:
///   FIREBASE_PROJECT_ID, FIREBASE_MESSAGING_SENDER_ID,
///   FIREBASE_ANDROID_API_KEY, FIREBASE_ANDROID_APP_ID
///   (iOS: FIREBASE_IOS_API_KEY, FIREBASE_IOS_APP_ID, FIREBASE_IOS_BUNDLE_ID)
/// The values are in the Firebase console, or in the google-services.json
/// it gives you for the app.
class PushService {
  PushService._();
  static final instance = PushService._();

  /// Which app this phone is registered as, in push_devices.
  static const app = 'vendor';

  bool _ready = false;
  bool _registering = false;

  /// This app install's Firebase Installation ID: what FCM sends to.
  String? _token;
  String? _registeredFor;
  void Function(String? orderId)? _onOpen;

  /// Call once, after Supabase is up and the app is running. [onOpen] runs
  /// when the vendor taps a notification, with its order if it has one.
  Future<void> start({required void Function(String? orderId) onOpen}) async {
    _onOpen = onOpen;
    final options = _options();
    if (options == null) {
      debugPrint('Push notifications are off: no Firebase settings in .env');
      return;
    }
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: options);
    } catch (e) {
      debugPrint('Push notifications are off: $e');
      return;
    }
    _ready = true;

    final messaging = FirebaseMessaging.instance;
    // A new ID for this install (after a reset by Firebase): send it again.
    messaging.onRegistered.listen((fid) {
      if (fid == _token) return;
      _token = fid;
      _registeredFor = null;
      _register();
    });
    // Also fires straight away with the current session.
    supabase.auth.onAuthStateChange.listen((state) {
      if (state.session != null) _register();
    });

    FirebaseMessaging.onMessageOpenedApp.listen(_opened);
    final launchedFrom = await messaging.getInitialMessage();
    if (launchedFrom != null) _opened(launchedFrom);
  }

  /// Call before signing out, so this phone stops getting the account's
  /// notifications.
  Future<void> forget() async {
    final token = _token;
    _registeredFor = null;
    if (!_ready || token == null) return;
    try {
      await supabase
          .rpc('unregister_push_device', params: {'p_token': token})
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('Could not remove this phone from push: $e');
    }
    // Offline, the row above may stay: this install stops being a target,
    // and the server forgets dead ones the next time it sends.
    try {
      await FirebaseMessaging.instance.unregister().timeout(
        const Duration(seconds: 5),
      );
      _token = null;
    } catch (_) {}
  }

  Future<void> _register() async {
    final uid = supabase.auth.currentUser?.id;
    if (!_ready || uid == null || _registeredFor == uid || _registering) {
      return;
    }
    _registering = true;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      // Done once registration has finished, so the ID is a live target.
      await messaging.register();
      final token = await FirebaseInstallations.instance.getId();
      _token = token;
      await supabase.rpc(
        'register_push_device',
        params: {'p_token': token, 'p_app': app, 'p_platform': _platform},
      );
      _registeredFor = uid;
    } catch (e) {
      // Includes a database without the push migration yet: try again at
      // the next sign-in or app start.
      debugPrint('Push registration failed: $e');
    } finally {
      _registering = false;
    }
  }

  void _opened(RemoteMessage message) {
    final id = message.data['order_id'];
    final orderId = id is String && id.isNotEmpty ? id : null;
    // After the first frame, so the navigator exists on a cold start.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onOpen?.call(orderId));
  }

  static String get _platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  static FirebaseOptions? _options() {
    if (kIsWeb) return null;
    String? env(String key) {
      final value = dotenv.isInitialized ? dotenv.env[key]?.trim() : null;
      return value == null || value.isEmpty ? null : value;
    }

    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    final apiKey = env(
      ios ? 'FIREBASE_IOS_API_KEY' : 'FIREBASE_ANDROID_API_KEY',
    );
    final appId = env(ios ? 'FIREBASE_IOS_APP_ID' : 'FIREBASE_ANDROID_APP_ID');
    final projectId = env('FIREBASE_PROJECT_ID');
    final senderId = env('FIREBASE_MESSAGING_SENDER_ID');
    if (apiKey == null ||
        appId == null ||
        projectId == null ||
        senderId == null) {
      return null;
    }
    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: senderId,
      projectId: projectId,
      iosBundleId: ios ? env('FIREBASE_IOS_BUNDLE_ID') : null,
    );
  }
}
