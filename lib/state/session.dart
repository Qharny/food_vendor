import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/store_info.dart';
import '../services/vendor_api.dart';
import '../utils/error_message.dart';

enum SessionPhase {
  /// Checking for a saved sign-in.
  starting,
  signedOut,

  /// Signed in, matching the phone to a store.
  linking,

  /// Signed in, but no admin has linked this number to a store.
  notLinked,

  /// Signed in and running [Session.store].
  linked,

  /// Linking failed for another reason (offline, server error).
  failed,
}

/// Who is signed in and which store they run.
class Session extends ChangeNotifier {
  Session(this.api) {
    _auth = api.signedInChanges.listen(_onSignedIn);
    _onSignedIn(api.signedIn);
  }

  final VendorApi api;
  late final StreamSubscription<bool> _auth;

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
      _store = null;
      _message = null;
      _set(SessionPhase.signedOut);
    } else if (_phase == SessionPhase.starting || _phase == SessionPhase.signedOut) {
      link();
    }
  }

  Future<void> link() async {
    _message = null;
    _set(SessionPhase.linking);
    try {
      final storeId = await api.linkAccount();
      _store = await api.fetchStore(storeId);
      _set(SessionPhase.linked);
    } catch (e) {
      _message = friendlyError(e);
      // link_vendor_account's refusal: "This number isn't linked to a store yet..."
      _set(_message!.contains('linked to a store') ? SessionPhase.notLinked : SessionPhase.failed);
    }
  }

  /// Opens or closes the store for new orders. Throws on failure.
  Future<void> setOpen(bool open) async {
    _store = await api.setOpen(open);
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
