import 'dart:async';

import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
/// it gives you for the app. Android also needs the
/// firebase_messaging_installation_id_enabled flag in AndroidManifest.xml.
class PushService {
  PushService._();
  static final instance = PushService._();

  /// Which app this phone is registered as, in push_devices.
  static const app = 'vendor';

  /// A phone that couldn't be removed at sign-out (no connection), removed
  /// at the next chance.
  static const _pendingKey = 'push.pending_unregister';
  static const _timeout = Duration(seconds: 10);

  bool _ready = false;

  /// This app install's Firebase Installation ID: what FCM sends to.
  String? _token;
  String? _registeredFor;
  void Function(String? orderId)? _onOpen;
  final _opened = StreamController<String?>.broadcast();

  // Registering and removing the phone run one at a time, in order, so a
  // quick sign-out and sign-in, or a new installation ID arriving mid-way,
  // is never lost or undone by an older step finishing late.
  Future<void> _queue = Future.value();

  /// Tapped notifications, with their order if they have one.
  Stream<String?> get opened => _opened.stream;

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

    // A sign-out last time that couldn't reach the server.
    _enqueue(_removePending);

    final messaging = FirebaseMessaging.instance;
    // A new ID for this install (after a reset by Firebase): send it again.
    messaging.onRegistered.listen((fid) {
      if (fid == _token) return;
      _token = fid;
      _registeredFor = null;
      _enqueue(_register);
    });
    // Also fires straight away with the current session.
    supabase.auth.onAuthStateChange.listen((state) {
      if (state.session != null) _enqueue(_register);
    });

    FirebaseMessaging.onMessageOpenedApp.listen(_handleOpened);
    final launchedFrom = await messaging.getInitialMessage();
    if (launchedFrom != null) _handleOpened(launchedFrom);
  }

  /// Call before signing out, so this phone stops getting the account's
  /// notifications. Waits for any registration still in progress first.
  Future<void> forget() => _ready ? _enqueue(_forget) : Future.value();

  Future<void> _enqueue(Future<void> Function() step) {
    final next = _queue.then((_) => step()).catchError((Object e) {
      // Includes a database without the push migration yet: tried again at
      // the next sign-in or app start.
      debugPrint('Push: $e');
    });
    _queue = next;
    return next;
  }

  Future<void> _register() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null || _registeredFor == uid) return;
    await _removePending();

    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;
    // Done once registration has finished, so the ID is a live target.
    await messaging.register().timeout(_timeout);
    final token = await FirebaseInstallations.instance.getId().timeout(
      _timeout,
    );
    _token = token;
    // Signed out or switched meanwhile: the steps queued after this one
    // deal with the new state.
    if (supabase.auth.currentUser?.id != uid) return;

    await supabase
        .rpc(
          'register_push_device',
          params: {'p_token': token, 'p_app': app, 'p_platform': _platform},
        )
        .timeout(_timeout);
    _registeredFor = uid;
    // Now this account's: the old account's row is gone.
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_pendingKey) == token) await prefs.remove(_pendingKey);
  }

  Future<void> _forget() async {
    final token = _token;
    _registeredFor = null;
    if (token == null) return;
    final removed = await _removeOnServer(token);
    // Stops FCM delivering to this install at all, even if the server
    // still lists it.
    try {
      await FirebaseMessaging.instance.unregister().timeout(_timeout);
      _token = null;
    } catch (e) {
      debugPrint('Push: could not unregister from FCM: $e');
    }
    if (!removed) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingKey, token);
    }
  }

  Future<void> _removePending() async {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getString(_pendingKey);
    if (pending == null) return;
    if (await _removeOnServer(pending)) await prefs.remove(_pendingKey);
  }

  /// Works signed out too: holding the phone's ID is what counts.
  Future<bool> _removeOnServer(String token) async {
    try {
      await supabase
          .rpc('unregister_push_device', params: {'p_token': token})
          .timeout(_timeout);
      return true;
    } catch (e) {
      debugPrint('Push: could not remove this phone yet: $e');
      return false;
    }
  }

  void _handleOpened(RemoteMessage message) {
    final id = message.data['order_id'];
    final orderId = id is String && id.isNotEmpty ? id : null;
    // After the first frame, so the navigator exists on a cold start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _opened.add(orderId);
      _onOpen?.call(orderId);
    });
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
