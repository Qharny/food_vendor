import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Calls an RPC that accepts `p_idempotency_key`, so a retry can never do
/// the work twice (two stores, the same item added twice).
///
/// The key belongs to the request itself: calling again with the same
/// function and params reuses it until one attempt gets an answer from the
/// server. So a shop that taps Save again after a dropped
/// connection gets the store or item that may already exist, while a
/// different one, or a second after a successful one, gets a new key.
///
/// Dropped connections and timeouts are retried here, with the same key.
Future<dynamic> idempotentRpc(SupabaseClient client, String fn, Map<String, dynamic> params, {int retries = 2}) async {
  final intent = '$fn:${jsonEncode(params)}';
  final key = IdempotencyKeys.forIntent(intent);
  for (var attempt = 0; ; attempt++) {
    try {
      final result = await client.rpc(fn, params: {...params, 'p_idempotency_key': key});
      IdempotencyKeys.done(intent);
      return result;
    } catch (e) {
      if (e is PostgrestException && e.code == 'PGRST202') {
        // The database doesn't take keys yet (migration not applied):
        // the call as it was before.
        IdempotencyKeys.done(intent);
        return client.rpc(fn, params: params);
      }
      if (!isTransientError(e)) {
        // The server answered (a refusal rolls back, recording nothing):
        // the next attempt is a fresh request.
        IdempotencyKeys.done(intent);
        rethrow;
      }
      // Unknown outcome: keep the key so any later retry is safe.
      if (attempt >= retries) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 600 * (attempt + 1)));
    }
  }
}

/// Keys for requests that haven't had an answer yet.
///
/// One per function: sending a different request to the same function
/// (another cart, another item) drops the earlier unanswered key, so coming
/// back to that earlier request later counts as a new one.
class IdempotencyKeys {
  static final Map<String, ({String intent, String key})> _pending = {};
  static final Random _random = Random.secure();

  static String forIntent(String intent) {
    final fn = intent.split(':').first;
    final current = _pending[fn];
    if (current != null && current.intent == intent) return current.key;
    final key = newKey();
    _pending[fn] = (intent: intent, key: key);
    return key;
  }

  static void done(String intent) {
    final fn = intent.split(':').first;
    if (_pending[fn]?.intent == intent) _pending.remove(fn);
  }

  @visibleForTesting
  static void reset() => _pending.clear();

  /// A random (version 4) UUID.
  static String newKey() {
    final b = List<int>.generate(16, (_) => _random.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }
}

/// No answer from the server: the request may or may not have gone through.
bool isTransientError(Object e) {
  if (e is TimeoutException) return true;
  // package:http reports network failures as ClientException or a
  // subclass of it (_ClientSocketException on mobile).
  if (e is http.ClientException) return true;
  // Raw socket and TLS failures from dart:io, matched by name so this
  // also compiles for the web.
  const names = {'SocketException', 'HandshakeException', 'HttpException'};
  if (names.contains(e.runtimeType.toString())) return true;
  if (e is PostgrestException) {
    // Gateway errors: the database may have finished the work.
    return const {'502', '503', '504'}.contains(e.code);
  }
  return false;
}

/// Runs a request that is safe to repeat, retrying when the connection
/// drops before the server answers. For calls the server treats as "same
/// request, same answer" (accept, reject, ready) or that set a value
/// (open/closed, a price, the store's details).
Future<T> retryTransient<T>(Future<T> Function() call, {int retries = 2}) async {
  for (var attempt = 0; ; attempt++) {
    try {
      return await call();
    } catch (e) {
      if (!isTransientError(e) || attempt >= retries) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 600 * (attempt + 1)));
    }
  }
}
