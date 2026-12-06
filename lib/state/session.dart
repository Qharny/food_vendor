import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../models/opening_hours.dart';
import '../models/store_info.dart';
import '../services/local_store.dart';
import '../services/vendor_api.dart';
import '../utils/error_message.dart';

enum SessionPhase {
  /// Checking for a saved sign-in.
  starting,
  signedOut,

  /// Signed in, matching the phone to a store.
  linking,

  /// Signed in, but this number has no store yet: offer to open one.
  notLinked,

  /// Signed in and running [Session.store].
  linked,

  /// Linking failed for another reason (offline, server error).
  failed,
}

/// Thrown by a store action whose reply came back after its account signed
/// out (or another signed in). Nothing was kept on the phone; the change may
/// still have reached the server.
class SessionEnded implements Exception {
  const SessionEnded();

  @override
  String toString() => 'You were signed out before this finished.';
}

/// Who is signed in and which store they run.
class Session extends ChangeNotifier {
  Session(this.api, {LocalStore? cache}) : cache = cache ?? LocalStore.memory() {
    _auth = api.signedInChanges.listen(_onSignedIn);
    _onSignedIn(api.signedIn);
  }

  final VendorApi api;
  final LocalStore cache;
  late final StreamSubscription<bool> _auth;

  /// Bumped on every sign-out. A store request remembers the value (and the
  /// phone) it started under, and its answer is dropped if either changed:
  /// a slow reply for the last account mustn't land on the next one.
  int _authGeneration = 0;

  SessionPhase _phase = SessionPhase.starting;
  StoreInfo? _store;
  String? _message;

  SessionPhase get phase => _phase;
  StoreInfo? get store => _store;

  /// Why linking didn't work, for [SessionPhase.notLinked] and [SessionPhase.failed].
  String? get message => _message;
  String? get phone => api.phone;

  void _onSignedIn(bool signedIn) {
    if (!signedIn) {
      _authGeneration++;
      _store = null;
      _message = null;
      // The next person to sign in on this phone mustn't see this shop.
      // clearCache also refuses saves from fetches already in flight.
      cache.clearCache();
      _set(SessionPhase.signedOut);
    } else if (_phase == SessionPhase.starting || _phase == SessionPhase.signedOut) {
      // Open straight onto the store from last time, then check it in the
      // background. A counter phone that wakes up offline still shows the
      // board instead of an error.
      final phone = api.phone;
      final saved = phone == null ? null : cache.store(phone);
      if (saved != null) {
        _store = saved;
        _set(SessionPhase.linked);
        link(quiet: true);
      } else {
        link();
      }
    }
  }

  /// Matches the phone to its store. With [quiet], the saved store stays on
  /// screen while this runs and is kept if the check can't get through;
  /// only a definite "no store for this number" replaces it.
  Future<void> link({bool quiet = false}) async {
    final asked = _ask();
    _message = null;
    if (!quiet) _set(SessionPhase.linking);
    try {
      final storeId = await api.linkAccount();
      if (!_keep(asked, await api.fetchStore(storeId))) return;
      _set(SessionPhase.linked);
    } catch (e) {
      // Signed out (or someone else signed in) meanwhile: not ours to report.
      if (!_current(asked)) return;
      final noStore = isNoStore(e);
      if (quiet && !noStore) return;
      _message = friendlyError(e);
      if (noStore) {
        _store = null;
        cache.clearCache();
      }
      _set(noStore ? SessionPhase.notLinked : SessionPhase.failed);
    }
  }

  /// Who a store request is being made for. Take it before the request.
  ({int generation, String? phone, int cacheGeneration}) _ask() =>
      (generation: _authGeneration, phone: api.phone, cacheGeneration: cache.generation);

  bool _current(({int generation, String? phone, int cacheGeneration}) asked) =>
      asked.generation == _authGeneration && asked.phone == api.phone;

  /// Sets the store and saves it for the next launch, unless the session
  /// that [asked] has ended. Returns whether it was kept.
  bool _keep(({int generation, String? phone, int cacheGeneration}) asked, StoreInfo store) {
    if (!_current(asked)) return false;
    _store = store;
    final phone = asked.phone;
    if (phone != null) cache.saveStore(phone, store, generation: asked.cacheGeneration);
    return true;
  }

  /// Runs a store request and keeps its answer, or throws [SessionEnded]
  /// if the session that made it has ended, so callers never report
  /// success for a reply that was dropped.
  Future<void> _request(Future<StoreInfo> Function() call) async {
    final asked = _ask();
    if (!_keep(asked, await call())) throw const SessionEnded();
  }

  /// link_vendor_account's "no store for this number" (FH404; older
  /// backends only had the message).
  static bool isNoStore(Object e) =>
      (e is PostgrestException && e.code == 'FH404') || e.toString().contains('linked to a store');

  /// Opens a draft store for this number. Throws on failure.
  Future<void> createStore({
    required String name,
    required String category,
    required String ownerName,
    String? description,
  }) async {
    await _request(
      () => api.createStore(name: name, category: category, ownerName: ownerName, description: description),
    );
    _message = null;
    _set(SessionPhase.linked);
  }

  /// Saves store details. Throws on failure.
  Future<void> updateStore({
    String? name,
    String? category,
    String? ownerName,
    String? description,
    String? location,
    double? latitude,
    double? longitude,
    String? imageUrl,
    String? storefrontImageUrl,
  }) async {
    await _request(() => api.updateStore(
      name: name,
      category: category,
      ownerName: ownerName,
      description: description,
      location: location,
      latitude: latitude,
      longitude: longitude,
      imageUrl: imageUrl,
      storefrontImageUrl: storefrontImageUrl,
    ));
    notifyListeners();
  }

  /// Uploads a photo for this store and returns its URL. Throws on failure.
  Future<String> uploadImage(Uint8List bytes, String extension) => api.uploadImage(_store!.id, bytes, extension);

  /// Saves opening hours. Throws on failure.
  Future<void> setHours(OpeningHours hours, {required bool autoOpen}) async {
    await _request(() => api.setHours(hours, autoOpen: autoOpen));
    notifyListeners();
  }

  /// Publishes the draft. Throws, naming what's missing, on failure.
  Future<void> goLive() async {
    await _request(() => api.goLive());
    notifyListeners();
  }

  /// Picks up changes made elsewhere: probation ending, a suspension, an
  /// automatic close after missed orders. Quiet on failure.
  Future<void> refreshStore() async {
    final store = _store;
    if (store == null) return;
    try {
      await _request(() => api.fetchStore(store.id));
      notifyListeners();
    } catch (_) {}
  }

  /// Opens or closes the store for new orders. Throws on failure.
  Future<void> setOpen(bool open) async {
    await _request(() => api.setOpen(open));
    notifyListeners();
  }

  Future<void> signOut() => api.signOut();

  void _set(SessionPhase phase) {
    _phase = phase;
    notifyListeners();
  }

  @override
  void dispose() {
    _auth.cancel();
    super.dispose();
  }
}
