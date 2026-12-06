import 'package:flutter_test/flutter_test.dart';
import 'package:food_vendor/models/vendor_order.dart';
import 'package:food_vendor/state/orders_state.dart';
import 'package:food_vendor/utils/error_message.dart';
import 'package:food_vendor/utils/format.dart';
import 'package:food_vendor/utils/phone.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_api.dart';

void main() {
  group('Ghana phone numbers', () {
    test('accepts the usual ways of writing one', () {
      for (final input in ['0241234567', '024 123 4567', '241234567', '+233 24 123 4567', '233241234567', '(024) 123-4567']) {
        expect(toGhanaPhone(input), '+233241234567', reason: input);
      }
    });

    test('rejects landlines, short numbers and other countries', () {
      for (final input in ['', '12345', '0302123456', '+44 7700 900123', '02412345678']) {
        expect(toGhanaPhone(input), isNull, reason: input);
      }
    });

    test('formats for display', () {
      expect(formatGhanaPhone('+233241234567'), '+233 24 123 4567');
      expect(formatGhanaPhone('not a number'), 'not a number');
    });
  });

  group('VendorOrder', () {
    test('parses a row with items, toppings and notes', () {
      final o = VendorOrder.fromRow(orderRow(id: '6f1e2d3c-aaaa-bbbb-cccc-0123456abcde', notes: '  Gate is blue  '));
      expect(o.code, '#6ABCDE');
      expect(o.notes, 'Gate is blue');
      expect(o.lines, hasLength(2));
      expect(o.lines.first.note, 'Extra pepper');
      expect(o.lines.last.toppings, ['Groundnuts']);
      expect(o.itemCount, 3);
    });

    test('blank notes become null, cancelled lines are left out of the count', () {
      final o = VendorOrder.fromRow(orderRow(id: 'x', notes: '   ', items: [
        {'food_item_id': 'a', 'quantity': 2, 'unit_price': 1, 'note': ' ', 'toppings': null, 'cancelled': false},
        {'food_item_id': 'b', 'quantity': 5, 'unit_price': 1, 'cancelled': true},
      ]));
      expect(o.notes, isNull);
      expect(o.lines.first.note, isNull);
      expect(o.itemCount, 2);
    });

    test('stages', () {
      OrderStage stage(Map<String, dynamic> row) => VendorOrder.fromRow(row).stage;
      expect(stage(orderRow(id: '1')), OrderStage.incoming);
      expect(stage(orderRow(id: '2', vendorStatus: 'accepted', status: 'Assigned')), OrderStage.preparing);
      expect(stage(orderRow(id: '3', vendorStatus: 'ready', status: 'Assigned')), OrderStage.ready);
      expect(stage(orderRow(id: '4', vendorStatus: 'ready', status: 'Picked Up')), OrderStage.done);
      expect(stage(orderRow(id: '5', vendorStatus: 'ready', status: 'Delivered')), OrderStage.done);
      expect(stage(orderRow(id: '6', vendorStatus: 'rejected', status: 'Cancelled', reason: 'Too busy')), OrderStage.done);
      expect(stage(orderRow(id: '7', vendorStatus: 'rejected', status: 'Cancelled', reason: timeoutReason)), OrderStage.missed);
      expect(stage(orderRow(id: '8', vendorStatus: 'accepted', status: 'Cancelled')), OrderStage.cancelled);
    });

    test('answer-by is five minutes after the clock started', () {
      final since = DateTime.utc(2026, 12, 5, 12);
      final o = VendorOrder.fromRow(orderRow(id: '1', awaitingSince: since));
      expect(o.answerBy!.toUtc(), DateTime.utc(2026, 12, 5, 12, 5));
    });

    test('ready-by is the accept time plus the prep time', () {
      final at = DateTime.utc(2026, 12, 5, 12);
      final o = VendorOrder.fromRow(orderRow(id: '1', vendorStatus: 'accepted', acceptedAt: at, prep: 20));
      expect(o.readyBy!.toUtc(), DateTime.utc(2026, 12, 5, 12, 20));
    });
  });

  group('formatting', () {
    test('countdown', () {
      expect(countdown(const Duration(minutes: 4, seconds: 59)), '4:59');
      expect(countdown(const Duration(seconds: 7)), '0:07');
      expect(countdown(const Duration(seconds: -3)), '0:00');
    });

    test('ago', () {
      final now = DateTime(2026, 12, 5, 12);
      expect(ago(now.subtract(const Duration(seconds: 20)), now: now), 'just now');
      expect(ago(now.subtract(const Duration(minutes: 12)), now: now), '12 min ago');
      expect(ago(now.subtract(const Duration(hours: 2)), now: now), '2 h ago');
      expect(ago(now.subtract(const Duration(hours: 30)), now: now), 'yesterday');
      expect(ago(now.subtract(const Duration(days: 4)), now: now), '4 days ago');
      expect(ago(DateTime(2026, 3, 9), now: DateTime(2026, 12, 6)), '9 Mar 2026');
      // 25 hours back but two calendar days: not "yesterday".
      expect(ago(DateTime(2026, 12, 7, 23, 30), now: DateTime(2026, 12, 9, 0, 30)), '2 days ago');
    });

    test('cedis', () => expect(cedis(45), '₵45.00'));
  });

  group('friendlyError', () {
    test("passes the backend's own sentences through", () {
      expect(friendlyError(const PostgrestException(message: "This order can't be rejected any more.")),
          "This order can't be rejected any more.");
    });

    test('turns network failures into an offline message', () {
      expect(friendlyError(Exception('SocketException: Failed host lookup: x.supabase.co')), contains('No internet'));
    });

    test('hides database internals', () {
      expect(friendlyError(const PostgrestException(message: 'column "foo" does not exist')),
          'Something went wrong. Please try again.');
    });
  });

  group('OrdersState', () {
    test('buckets orders and sorts the most urgent first', () async {
      final now = DateTime.now().toUtc();
      final api = FakeVendorApi(orders: [
        orderRow(id: 'late', awaitingSince: now.subtract(const Duration(minutes: 1))),
        orderRow(id: 'early', awaitingSince: now.subtract(const Duration(minutes: 4))),
        orderRow(id: 'cooking', vendorStatus: 'accepted', status: 'Assigned', acceptedAt: now, prep: 10),
        orderRow(id: 'gone', vendorStatus: 'accepted', status: 'Cancelled'),
        orderRow(id: 'collected', vendorStatus: 'ready', status: 'On The Way'),
      ]);
      final state = OrdersState(api, 'store-1');
      await state.refresh();

      expect(state.at(OrderStage.incoming).map((o) => o.id), ['early', 'late']);
      expect(state.at(OrderStage.preparing).map((o) => o.id), ['cooking']);
      expect(state.at(OrderStage.ready), isEmpty);
      expect(state.closed.map((o) => o.id), ['gone']);
      expect(state.ringing, isTrue);

      state.dismiss('gone');
      expect(state.closed, isEmpty);
    });

    test('accepting stops the ringing; a failed action still refreshes', () async {
      final api = FakeVendorApi(orders: [orderRow(id: 'a')]);
      final state = OrdersState(api, 'store-1');
      await state.refresh();

      await state.accept('a', 30);
      expect(api.calls, contains('accept:a:30'));
      expect(state.ringing, isFalse);
      expect(state.byId('a')!.stage, OrderStage.preparing);

      api.calls.clear();
      await expectLater(state.accept('a', 30), throwsException);
      expect(api.calls.last, 'fetchOrders');
      expect(state.isBusy('a'), isFalse);
    });

    test('reject switches off sold-out items and reports the ones that failed', () async {
      final api = FakeVendorApi(orders: [orderRow(id: 'a')], menu: [...sampleMenu]);
      final state = OrdersState(api, 'store-1');
      await state.refresh();

      final failed = await state.reject('a', 'Sold out: Jollof rice', switchOff: {'jollof': 'Jollof rice', 'missing': 'Ghost'});
      expect(failed, ['Ghost']);
      expect(api.menu.firstWhere((m) => m.id == 'jollof').available, isFalse);
      expect(state.byId('a')!.stage, OrderStage.done);
    });

    test('keeps the last good board when a refresh fails', () async {
      final api = FakeVendorApi(orders: [orderRow(id: 'a')]);
      final state = OrdersState(api, 'store-1');
      await state.refresh();
      api.failNext = Exception('SocketException: Network is unreachable');
      await state.refresh();
      expect(state.at(OrderStage.incoming), hasLength(1));
      expect(state.loadError, contains('No internet'));
    });
  });
}
