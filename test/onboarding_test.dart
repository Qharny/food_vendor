import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_vendor/main.dart';
import 'package:food_vendor/models/store_info.dart';
import 'package:food_vendor/screens/location_screen.dart';
import 'package:food_vendor/services/device.dart';
import 'package:food_vendor/state/connection.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'fake_api.dart';

Future<void> _launch(WidgetTester tester, FakeVendorApi api) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(VendorApp(
    api: api,
    connection: Connection(const Stream.empty()),
    alert: FakeAlert(),
    keepAwake: false,
  ));
  await tester.pumpAndSettle();
}

/// Brings [finder] on screen, scrolling the page's list either way (lists
/// only build what's near the screen).
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  final list = find.byType(Scrollable).first;
  if (finder.evaluate().isEmpty) {
    try {
      await tester.scrollUntilVisible(finder, 250, scrollable: list, maxScrolls: 20);
    } on StateError {
      await tester.scrollUntilVisible(finder, -250, scrollable: list, maxScrolls: 40);
    }
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    LocationScreen.showTiles = false;
    Device.pickPhoto = (_) async => (bytes: Uint8List.fromList([1, 2, 3]), extension: 'jpg');
    Device.currentPosition = () async => const LatLng(5.6806, -0.1664);
  });

  testWidgets('a new shop opens a store, sets it up and goes live', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233501112222');
    await _launch(tester, api);

    // No store for this number: offer to open one.
    expect(find.text('Open your store'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-store')));
    await tester.pumpAndSettle();

    // Details
    await _scrollTo(tester, find.byKey(const Key('save-details')));
    await tester.tap(find.byKey(const Key('save-details')));
    await tester.pump();
    expect(find.text('Give your shop a name.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('shop-name')), "Ama's Kitchen");
    await tester.enterText(find.byKey(const Key('owner-name')), 'Ama Mensah');
    await tester.tap(find.text('Local food'));
    await _scrollTo(tester, find.byKey(const Key('save-details')));
    await tester.tap(find.byKey(const Key('save-details')));
    await tester.pumpAndSettle();
    expect(api.calls, contains("createStore:Ama's Kitchen:Local food:Ama Mensah"));

    // Setup checklist; Go live waits for everything.
    expect(find.text('Set up your store'), findsOneWidget);
    expect(find.textContaining('3 steps to go'), findsOneWidget);
    await _scrollTo(tester, find.byKey(const Key('go-live')));
    expect(tester.widget<FilledButton>(find.byKey(const Key('go-live'))).onPressed, isNull);
    await _scrollTo(tester, find.text('Cover photo'));

    // Cover photo
    await tester.tap(find.textContaining('This is the first thing customers see'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('upload:new-store'));
    expect(api.store.imageUrl, contains('/store-images/new-store/'));

    // Map pin: starts at the phone's position
    await _scrollTo(tester, find.text('Pin your shop on the map'));
    await tester.tap(find.text('Pin your shop on the map'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('landmark')), 'Opposite Shell, Madina');
    await tester.tap(find.byKey(const Key('save-location')));
    await tester.pumpAndSettle();
    expect(api.store.latitude, 5.6806);
    expect(api.store.location, 'Opposite Shell, Madina');
    expect(find.text('Opposite Shell, Madina'), findsOneWidget);

    // Three menu items
    await _scrollTo(tester, find.text('Add at least 3 menu items'));
    await tester.tap(find.text('Add at least 3 menu items'));
    await tester.pumpAndSettle();
    for (final (name, price, section) in [('Waakye', '25', 'Rice'), ('Jollof', '30', 'Rice'), ('Sobolo', '5', 'Drinks')]) {
      await tester.tap(find.byKey(const Key('add-item')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-name')), name);
      await tester.enterText(find.byKey(const Key('item-price')), price);
      await tester.enterText(find.byKey(const Key('item-section')), section);
      await _scrollTo(tester, find.byKey(const Key('save-item')));
      await tester.tap(find.byKey(const Key('save-item')));
      await tester.pumpAndSettle();
    }
    expect(api.menu.map((m) => m.name), ['Waakye', 'Jollof', 'Sobolo']);
    expect(find.text('Rice'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('3 of 3 added'), findsOneWidget);
    await _scrollTo(tester, find.byKey(const Key('go-live')));
    await tester.tap(find.byKey(const Key('go-live')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('goLive'));

    // Live: the order board, open, with the "new" note on the Store tab.
    expect(find.textContaining('No new orders'), findsOneWidget);
    await tester.tap(find.text('Store'));
    await tester.pumpAndSettle();
    expect(find.text('New on Mo Tsɔmi'), findsOneWidget);
  });

  testWidgets('edit an item, and refuse an empty price', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu]);
    await _launch(tester, api);
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jollof rice'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('item-price')), '');
    await _scrollTo(tester, find.byKey(const Key('save-item')));
    await tester.tap(find.byKey(const Key('save-item')));
    await tester.pump();
    expect(find.textContaining('Enter a price'), findsOneWidget);

    await _scrollTo(tester, find.byKey(const Key('item-name')));
    await tester.enterText(find.byKey(const Key('item-name')), 'Jollof with chicken');
    await tester.enterText(find.byKey(const Key('item-price')), '32');
    await _scrollTo(tester, find.byKey(const Key('save-item')));
    await tester.tap(find.byKey(const Key('save-item')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('saveItem:jollof:Jollof with chicken:32.0:Rice'));
    expect(find.text('Jollof with chicken'), findsOneWidget);
  });

  testWidgets('a new item whose labels fail is not added twice on retry', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu]);
    await _launch(tester, api);
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-item')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item-name')), 'Red red');
    await tester.enterText(find.byKey(const Key('item-price')), '20');
    await tester.enterText(find.byKey(const Key('item-section')), 'Beans');
    await _scrollTo(tester, find.byKey(const Key('diet-vegan')));
    await tester.tap(find.byKey(const Key('diet-vegan')));
    api.failNextDiets = PostgrestException(message: 'Network down');
    await _scrollTo(tester, find.byKey(const Key('save-item')));
    await tester.tap(find.byKey(const Key('save-item')));
    await tester.pumpAndSettle();
    expect(find.textContaining('dietary labels aren'), findsOneWidget);
    expect(api.menu.where((m) => m.name == 'Red red'), hasLength(1));

    await _scrollTo(tester, find.byKey(const Key('save-item')));
    await tester.tap(find.byKey(const Key('save-item')));
    await tester.pumpAndSettle();
    final redRed = api.menu.where((m) => m.name == 'Red red').toList();
    expect(redRed, hasLength(1));
    expect(redRed.single.diets, {'vegan', 'vegetarian'});
  });

  testWidgets('label an item vegan, which also makes it vegetarian', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu]);
    await _launch(tester, api);
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jollof rice'));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.byKey(const Key('diet-vegan')));
    await tester.tap(find.byKey(const Key('diet-vegan')));
    await tester.pump();
    expect(tester.widget<FilterChip>(find.byKey(const Key('diet-vegetarian'))).selected, isTrue);

    await _scrollTo(tester, find.byKey(const Key('save-item')));
    await tester.tap(find.byKey(const Key('save-item')));
    await tester.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('setItemDiets:jollof:')), hasLength(1));
    expect(api.menu.firstWhere((m) => m.id == 'jollof').diets, {'vegan', 'vegetarian'});

    // Saving again without touching the labels doesn't send them again.
    await tester.tap(find.text('Jollof rice'));
    await tester.pumpAndSettle();
    await _scrollTo(tester, find.byKey(const Key('save-item')));
    await tester.tap(find.byKey(const Key('save-item')));
    await tester.pumpAndSettle();
    expect(api.calls.where((c) => c.startsWith('setItemDiets:')), hasLength(1));
  });

  testWidgets('delete an item after confirming', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu]);
    await _launch(tester, api);
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kelewele'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete item'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('deleteItem:kelewele'));
    expect(find.text('Kelewele'), findsNothing);
  });

  testWidgets('a paused store says so instead of offering the open switch', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu]);
    api.store = const StoreInfo(
      id: 'store-1',
      name: 'Auntie Ama Chop Bar',
      category: 'Local food',
      deliveryFee: 10,
      isOpen: false,
      status: StoreStatus.suspended,
      suspendedReason: 'Missed 3 orders in your first week',
    );
    await _launch(tester, api);
    await tester.tap(find.text('Store'));
    await tester.pumpAndSettle();
    expect(find.text('Mo Tsɔmi has paused your store'), findsOneWidget);
    expect(find.textContaining('Missed 3 orders'), findsOneWidget);
  });
}
