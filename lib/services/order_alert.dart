import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// The new-order alert: a chime that loops, with a buzz each time round,
/// until every new order has been accepted or rejected.
///
/// It plays with the phone on silent, because a counter phone set to
/// silent is the usual way orders get missed. It only rings while the app
/// is running; ringing from the background needs push notifications.
class OrderAlert {
  final AudioPlayer _player = AudioPlayer(playerId: 'new-order');
  Timer? _buzz;
  bool _ringing = false;

  bool get ringing => _ringing;

  Future<void> start() async {
    if (_ringing) return;
    _ringing = true;
    _buzz = Timer.periodic(const Duration(milliseconds: 2220), (_) => HapticFeedback.vibrate());
    unawaited(HapticFeedback.vibrate());
    try {
      await _player.setAudioContext(AudioContextConfig(respectSilence: false, stayAwake: true).build());
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.play(AssetSource('sounds/new_order.wav'), volume: 1);
    } catch (_) {
      // No audio device (or the platform refused): the buzz and the
      // on-screen order still get attention.
    }
  }

  Future<void> stop() async {
    if (!_ringing) return;
    _ringing = false;
    _buzz?.cancel();
    _buzz = null;
    try {
      await _player.stop();
    } catch (_) {}
  }

  Future<void> dispose() async {
    _buzz?.cancel();
    await _player.dispose();
  }
}
