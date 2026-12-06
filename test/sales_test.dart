import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_vendor/main.dart';
import 'package:food_vendor/services/local_store.dart';
import 'package:food_vendor/state/connection.dart';
import 'package:food_vendor/state/sales_state.dart';

import 'fake_api.dart';

/// A collected order: [daysAgo] days before [now], at [hour].
Map<String, dynamic> sale(String id, DateTime now, {int daysAgo = 0, int hour = 12, bool cash = false, int jollof = 1}) {
  final at = DateTime(now.year, now.month, now.day - daysAgo, hour);
  return {
    ...orderRow(
      id: id,
      status: 'Delivered',
      vendorStatus: 'ready',
      createdAt: at.toUtc(),
      items: [
        {'food_item_id': 'jollof', 'quantity': jollof, 'unit_price': 25.0, 'toppings': [], 'cancelled': false},
        {'food_item_id': 'kelewele', 'quantity': 1, 'unit_price': 5.0, 'toppings': [], 'cancelled': false},
      ],
    ),
    'payment_state': cash ? 'cod' : 'paid',
  };
}

void main() {
  final now = DateTime(2026, 12, 6, 15, 30);

  group('SalesState', () {
    test('totals each period, splits cash, and ranks dishes', () async {
      final api = FakeVendorApi(orders: [
        sale('a', now, hour: 9),
        sale('b', now, hour: 13, cash: true, jollof: 3),
        sale('c', now, daysAgo: 3),
        sale('d', now, daysAgo: 20),
        // Not sales: still on the counter, and rejected.
        orderRow(id: 'e', vendorStatus: 'ready', status: 'Assigned'),
        orderRow(id: 'f', vendorStatus: 'rejected', status: 'Cancelled'),
      ]);
      final sales = SalesState(api, 'store-1', clock: () => now);
      await sales.load();

      expect((sales.orderCount, sales.total), (2, 110.0));
      expect(sales.split, (cash: 55.0, paid: 55.0, unpaid: 0.0));
      expect(sales.bestSellers().first, (foodItemId: 'jollof', quantity: 4));
      // Today by hour, 6am to 10pm; the 9am and 1pm bars hold the sales.
      final hours = sales.buckets;
      expect(hours.first.start.hour, 6);
      expect(hours.last.start.hour, 22);
      expect([for (final b in hours) if (b.orders > 0) b.start.hour], [9, 13]);

      sales.setPeriod(SalesPeriod.week);
      expect(sales.orderCount, 3);
      expect(sales.buckets, hasLength(7));
      expect(sales.selected, 6);

      sales.setPeriod(SalesPeriod.month);
      expect(sales.orderCount, 4);
      expect(sales.buckets, hasLength(30));
    });

    test('unpaid collected orders are not counted as paid', () async {
      final api = FakeVendorApi(orders: [
        sale('a', now, hour: 9),
        sale('b', now, hour: 10, cash: true),
        {...sale('c', now, hour: 11), 'payment_state': 'unpaid'},
      ]);
      final sales = SalesState(api, 'store-1', clock: () => now);
      await sales.load();
      expect(sales.split, (cash: 55.0, paid: 55.0, unpaid: 55.0));
      expect(sales.total, 165.0);
    });

    test('the picked bar stays on its hour when an earlier hour appears', () async {
      final api = FakeVendorApi(orders: [sale('a', now, hour: 9)]);
      final sales = SalesState(api, 'store-1', clock: () => now);
      await sales.load();
      final sixAm = sales.buckets.first;
      sales.select(sixAm);
      expect(sales.buckets[sales.selected].start.hour, 6);

      api.orders.add(sale('b', now, hour: 5));
      await sales.load(force: true);
      expect(sales.buckets.first.start.hour, 5);
      expect(sales.buckets[sales.selected].start.hour, 6);
    });

    test('a fetch that lands after sign-out does not re-save the sales', () async {
      final cache = LocalStore.memory();
      final api = FakeVendorApi(orders: [sale('a', now)]);
      final sales = SalesState(api, 'store-1', cache: cache, clock: () => now);
      final hold = api.holds['fetchSales'] = Completer<void>();
      final loading = sales.load();
      await cache.clearCache();
      hold.complete();
      await loading;
      expect(sales.total, 55.0);
      expect(cache.sales('store-1'), isNull);
    });

    test('does not refetch within two minutes, and keeps saved sales offline', () async {
      final cache = LocalStore.memory();
      var clock = now;
      final api = FakeVendorApi(orders: [sale('a', now)]);
      final sales = SalesState(api, 'store-1', cache: cache, clock: () => clock);
      await sales.load();
      await sales.load();
      expect(api.calls.where((c) => c == 'fetchSales'), hasLength(1));

      // Next launch, offline: the saved sales show straight away.
      clock = now.add(const Duration(minutes: 5));
      api.failNext = Exception('SocketException: Network is unreachable');
      final again = SalesState(api, 'store-1', cache: cache, clock: () => clock);
      expect(again.hasData, isTrue);
      await again.load();
      expect(again.total, 55.0);
      expect(again.loadError, isNotNull);
    });
  });

  testWidgets('the Sales tab shows the total, chart and best sellers', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final today = DateTime.now();
    final api = FakeVendorApi(
      signedInAs: '+233241234567',
      menu: [...sampleMenu],
      orders: [sale('a', today, hour: 0), sale('b', today, hour: 0, cash: true)],
    );
    await tester.pumpWidget(VendorApp(
      api: api,
      connection: Connection(const Stream.empty()),
      alert: FakeAlert(),
      keepAwake: false,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sales'));
    await tester.pumpAndSettle();
    expect(find.text('Sold today'), findsOneWidget);
    expect(find.text('2 orders'), findsOneWidget);
    expect(find.byKey(const Key('sales-total')), findsOneWidget);
    expect(find.text('Cash to the rider'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Sold most'), 200);
    expect(find.text('Jollof rice'), findsOneWidget);
  });
}
