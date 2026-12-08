import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Whether the phone has a network. Actions are disabled offline: accepting
/// an order that can't reach Mo Tsɔmi would tell the customer nothing.
class Connection extends ChangeNotifier {
  Connection(Stream<bool> changes, {bool initial = true}) : _online = initial {
    _sub = changes.listen((online) {
      if (online == _online) return;
      _online = online;
      notifyListeners();
    });
  }

  /// Follows the device's connectivity.
  factory Connection.device() {
    bool online(List<ConnectivityResult> r) => r.any((c) => c != ConnectivityResult.none);
    final connectivity = Connectivity();
    final controller = StreamController<bool>();
    connectivity.checkConnectivity().then((r) => controller.add(online(r)));
    final sub = connectivity.onConnectivityChanged.listen((r) => controller.add(online(r)));
    controller.onCancel = sub.cancel;
    return Connection(controller.stream);
  }

  late final StreamSubscription<bool> _sub;
  bool _online;

  bool get online => _online;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
