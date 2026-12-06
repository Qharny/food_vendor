import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:food_vendor/services/idempotent_rpc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUp(IdempotencyKeys.reset);

  test('keys are random v4 UUIDs', () {
    final a = IdempotencyKeys.newKey();
    expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(IdempotencyKeys.newKey(), isNot(a));
  });

  test('the same request keeps its key until it gets an answer', () {
    final first = IdempotencyKeys.forIntent('place_order:{"cart":1}');
    expect(IdempotencyKeys.forIntent('place_order:{"cart":1}'), first);
    expect(IdempotencyKeys.forIntent('place_order:{"cart":2}'), isNot(first));
    IdempotencyKeys.done('place_order:{"cart":1}');
    expect(IdempotencyKeys.forIntent('place_order:{"cart":1}'), isNot(first));
  });

  test('only "no answer" errors count as transient', () {
    expect(isTransientError(TimeoutException('slow')), isTrue);
    expect(isTransientError(const PostgrestException(message: 'Bad gateway', code: '502')), isTrue);
    expect(isTransientError(const PostgrestException(message: 'Sold out', code: 'P0001')), isFalse);
    expect(isTransientError(StateError('x')), isFalse);
  });

  test('safe calls retry a dropped connection but not a refusal', () async {
    var calls = 0;
    expect(
      await retryTransient(() async {
        if (++calls < 2) throw TimeoutException('slow');
        return 'accepted';
      }),
      'accepted',
    );
    calls = 0;
    await expectLater(
      retryTransient(() async {
        calls++;
        throw const PostgrestException(message: 'Too late', code: 'P0001');
      }),
      throwsA(isA<PostgrestException>()),
    );
    expect(calls, 1);
  });

  test('going back to an earlier unanswered request gets a new key', () {
    final tea = IdempotencyKeys.forIntent('vendor_save_item:{"name":"Tea"}');
    IdempotencyKeys.forIntent('vendor_save_item:{"name":"Coffee"}');
    expect(IdempotencyKeys.forIntent('vendor_save_item:{"name":"Tea"}'), isNot(tea));
  });

  test('network failures from package:http count as transient, subclasses too', () {
    expect(isTransientError(http.ClientException('Connection reset')), isTrue);
    expect(isTransientError(_SocketLikeClientException('Failed host lookup')), isTrue);
  });
}

/// Like package:http's private _ClientSocketException.
class _SocketLikeClientException extends http.ClientException {
  _SocketLikeClientException(super.message);
}
