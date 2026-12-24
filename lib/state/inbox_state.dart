import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/vendor_notification.dart';
import '../services/vendor_api.dart';
import '../utils/error_message.dart';

/// The shop's notifications, kept current over the live connection, and
/// how many are still unread (for the bell on the order board).
class InboxState extends ChangeNotifier {
  InboxState(this.api);

  final VendorApi api;

  List<VendorNotification> _items = const [];
  bool _hasData = false;
  bool _fetching = false;
  bool _again = false;
  String? _loadError;
  StreamSubscription<void>? _live;

  List<VendorNotification> get items => _items;
  bool get hasData => _hasData;
  bool get loading => _fetching && !_hasData;
  String? get loadError => _loadError;
  int get unreadCount => _items.where((n) => !n.read).length;

  /// Loads now, then again whenever a notification arrives or the live
  /// connection comes back.
  void start() {
    _live ??= api.watchNotifications().listen((_) => load());
    load();
  }

  Future<void> load() async {
    // A change during a fetch fetches once more afterwards, not in parallel.
    if (_fetching) {
      _again = true;
      return;
    }
    _fetching = true;
    notifyListeners();
    try {
      _items = await api.fetchNotifications();
      _hasData = true;
      _loadError = null;
    } catch (e) {
      _loadError = friendlyError(e);
    } finally {
      _fetching = false;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      await load();
    }
  }

  /// Shown read straight away; a failed save is picked up by the next load.
  Future<void> markRead(String id) => _markRead({id});

  Future<void> markAllRead() => _markRead({for (final n in _items) if (!n.read) n.id});

  Future<void> _markRead(Set<String> ids) async {
    final unread = [for (final n in _items) if (ids.contains(n.id) && !n.read) n.id];
    if (unread.isEmpty) return;
    _items = [for (final n in _items) unread.contains(n.id) ? n.asRead() : n];
    notifyListeners();
    try {
      await api.markNotificationsRead(unread);
    } catch (_) {
      // Stays read on screen; the server keeps it unread until next time.
    }
  }

  @override
  void dispose() {
    _live?.cancel();
    super.dispose();
  }
}
