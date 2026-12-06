import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_vendor/models/opening_hours.dart';
import 'package:food_vendor/models/store_info.dart';
import 'package:food_vendor/models/vendor_order.dart';
import 'package:food_vendor/services/local_store.dart';
import 'package:food_vendor/state/menu_state.dart';
import 'package:food_vendor/state/orders_state.dart';
import 'package:food_vendor/state/session.dart';

import 'fake_api.dart';

void main() {
  group('LocalStore', () {
    test('round-trips the store, menu and orders', () async {
      final cache = LocalStore.memory();
      const store = StoreInfo(
        id: 's', name: 'Chop Bar', category: 'Local', deliveryFee: 10, isOpen: true,
        status: StoreStatus.draft, latitude: 5.6, longitude: -0.2, probation: true,
      );
      await cache.saveStore('+233241234567', store);
      final back = cache.store('+233241234567')!;
      expect((back.name, back.status, back.latitude, back.probation), ('Chop Bar', StoreStatus.draft, 5.6, true));
      expect(cache.store('+233200000000'), isNull);

      await cache.saveMenu('s', sampleMenu);
      expect(cache.menu('s')!.map((m) => (m.id, m.available)), [('jollof', true), ('kelewele', true), ('waakye', false)]);

      final order = VendorOrder.fromRow(orderRow(id: 'a', riderId: 'r1', notes: 'No onions'));
      await cache.saveOrders('s', [order]);
      final o = cache.orders('s')!.orders.single;
      expect((o.id, o.stage, o.riderAssigned, o.notes, o.itemCount), ('a', OrderStage.incoming, true, 'No onions', 3));
      expect(o.lines[1].toppings, ['Groundnuts']);
      expect(o.awaitingSince, order.awaitingSince);
    });

    test('drops a board older than 12 hours', () async {
      final cache = LocalStore.memory();
      final then = DateTime.now().subtract(const Duration(hours: 13));
      await cache.saveOrders('s', [VendorOrder.fromRow(orderRow(id: 'a'))], now: then);
      expect(cache.orders('s'), isNull);
    });

    test('treats unreadable entries as missing', () {
      final cache = LocalStore.memory({'cache.v1.menu.s': '{not json', 'cache.v1.store.p': '[1,2]'});
      expect(cache.menu('s'), isNull);
      expect(cache.store('p'), isNull);
    });

    test('clearing the cache keeps preferences', () async {
      final cache = LocalStore.memory();
      await cache.saveMenu('s', sampleMenu);
      await cache.setPrepMinutes(30);
      await cache.clearCache();
      expect(cache.menu('s'), isNull);
      expect(cache.prepMinutes, 30);
    });
  });

  group('sign-out', () {
    test('a menu or order fetch that lands after sign-out is not saved', () async {
      final cache = LocalStore.memory();
      final api = FakeVendorApi(orders: [orderRow(id: 'a')], menu: [...sampleMenu]);
      final menu = MenuState(api, 'store-1', cache: cache);
      final orders = OrdersState(api, 'store-1', cache: cache);
      final menuHold = api.holds['fetchMenu'] = Completer<void>();
      final ordersHold = api.holds['fetchOrders'] = Completer<void>();
      final loads = [menu.load(), orders.refresh()];
      await cache.clearCache();
      menuHold.complete();
      ordersHold.complete();
      await Future.wait(loads);
      expect(cache.menu('store-1'), isNull);
      expect(cache.orders('store-1'), isNull);
    });

    test("a store reply for the last account isn't kept for the next one", () async {
      final cache = LocalStore.memory();
      final api = FakeVendorApi(
        signedInAs: '+233241234567',
        storeIdForPhone: {'+233241234567': 'store-1', '+233201111111': 'store-2'},
      );
      final session = Session(api, cache: cache);
      await pumpEventQueue();
      expect(session.phase, SessionPhase.linked);

      // A refresh for A is in flight while A signs out and B signs in.
      final storeA = api.store;
      final hold = api.holds['fetchStore'] = Completer<void>();
      final refresh = session.refreshStore();
      api.holds.remove('fetchStore');
      await api.signOut();
      await pumpEventQueue();
      api.store = const StoreInfo(id: 'store-2', name: 'Kofi Waakye', category: 'Local', deliveryFee: 10, isOpen: true);
      await api.verifyCode('+233201111111', '123456');
      await pumpEventQueue();
      expect(session.store?.id, 'store-2');

      // A's reply arrives last.
      api.store = storeA;
      hold.complete();
      await refresh;
      expect(session.store?.id, 'store-2');
      expect(cache.store('+233201111111')?.id, 'store-2');
      expect(cache.store('+233241234567'), isNull);
    });
  });

  test('a save whose reply lands after sign-out fails instead of reporting success', () async {
    final api = FakeVendorApi(signedInAs: '+233241234567');
    final session = Session(api, cache: LocalStore.memory());
    await pumpEventQueue();
    final hold = api.holds['setHours'] = Completer<void>();
    final saving = session.setHours(OpeningHours.starter, autoOpen: false);
    await api.signOut();
    hold.complete();
    await expectLater(saving, throwsA(isA<SessionEnded>()));
    expect(session.store, isNull);
  });

  group('cached state', () {
    test('the menu shows the saved copy at once and keeps it when offline', () async {
      final cache = LocalStore.memory();
      await cache.saveMenu('store-1', sampleMenu);
      final api = FakeVendorApi()..failNext = Exception('SocketException: Network is unreachable');
      final menu = MenuState(api, 'store-1', cache: cache);
      expect(menu.loading, isFalse);
      expect(menu.items, hasLength(3));
      await menu.load();
      expect(menu.items, hasLength(3));
      expect(menu.loadError, isNotNull);
    });

    test('menu changes are saved for next time', () async {
      final cache = LocalStore.memory();
      final menu = MenuState(FakeVendorApi(menu: [...sampleMenu]), 'store-1', cache: cache);
      await menu.load();
      await menu.setAvailable('jollof', false);
      expect(cache.menu('store-1')!.firstWhere((m) => m.id == 'jollof').available, isFalse);
    });

    test('a saved board never rings until the server confirms it', () async {
      final cache = LocalStore.memory();
      await cache.saveOrders('store-1', [VendorOrder.fromRow(orderRow(id: 'a'))]);
      final api = FakeVendorApi(orders: [orderRow(id: 'a')]);
      final state = OrdersState(api, 'store-1', cache: cache);
      expect(state.at(OrderStage.incoming), hasLength(1));
      expect(state.savedAt, isNotNull);
      expect(state.ringing, isFalse);

      await state.refresh();
      expect(state.savedAt, isNull);
      expect(state.ringing, isTrue);
    });

    test('dismissed orders stay dismissed after a restart', () async {
      final cache = LocalStore.memory();
      final api = FakeVendorApi(orders: [orderRow(id: 'gone', vendorStatus: 'accepted', status: 'Cancelled')]);
      final first = OrdersState(api, 'store-1', cache: cache);
      await first.refresh();
      first.dismiss('gone');

      final second = OrdersState(api, 'store-1', cache: cache);
      await second.refresh();
      expect(second.closed, isEmpty);
    });

    test('opens on the saved store when the phone starts offline', () async {
      final cache = LocalStore.memory();
      final api = FakeVendorApi(signedInAs: '+233241234567');
      await cache.saveStore('+233241234567', api.store);
      api.failNext = Exception('SocketException: Network is unreachable');
      final session = Session(api, cache: cache);
      expect(session.phase, SessionPhase.linked);
      await pumpEventQueue();
      expect(session.phase, SessionPhase.linked);
      expect(session.store!.name, 'Auntie Ama Chop Bar');
    });

    test('signing out forgets the cached shop', () async {
      final cache = LocalStore.memory();
      final api = FakeVendorApi(signedInAs: '+233241234567');
      final session = Session(api, cache: cache);
      await pumpEventQueue();
      expect(cache.store('+233241234567'), isNotNull);
      await session.signOut();
      await pumpEventQueue();
      expect(cache.store('+233241234567'), isNull);
    });
  });
}
