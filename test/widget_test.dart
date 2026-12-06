
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_vendor/main.dart';
import 'package:food_vendor/state/connection.dart';
import 'package:food_vendor/widgets/visuals.dart';

import 'fake_api.dart';

Future<FakeAlert> _launch(WidgetTester tester, FakeVendorApi api, {bool online = true}) async {
  // A tall phone, so the order detail fits without scrolling.
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  final alert = FakeAlert();
  await tester.pumpWidget(VendorApp(
    api: api,
    connection: Connection(const Stream.empty(), initial: online),
    alert: alert,
    keepAwake: false,
  ));
  await tester.pumpAndSettle();
  return alert;
}

void main() {
  testWidgets('signs in with phone and code, then opens the board', (tester) async {
    final api = FakeVendorApi(menu: [...sampleMenu]);
    await _launch(tester, api);

    expect(find.text('Sign in to your store'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('phone-field')), '0241234');
    await tester.tap(find.text('Text me a code'));
    await tester.pump();
    expect(find.textContaining('Ghana mobile number'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('phone-field')), '024 123 4567');
    await tester.tap(find.text('Text me a code'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('sendCode:+233241234567'));
    expect(find.textContaining('+233 24 123 4567'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('code-field')), '000000');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.textContaining('invalid'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('code-field')), '123456');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Auntie Ama Chop Bar'), findsOneWidget);
    expect(find.textContaining('No new orders'), findsOneWidget);
  });

  testWidgets('a number with no store gets told what to do', (tester) async {
    await _launch(tester, FakeVendorApi(signedInAs: '+233559999999'));
    expect(find.text('Open your store'), findsOneWidget);
    expect(find.textContaining("doesn't have a store yet"), findsOneWidget);
  });

  testWidgets('a new order rings until it is accepted, then can be marked ready', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu], orders: [orderRow(id: 'order-0000-ab12cd')]);
    final alert = await _launch(tester, api);

    expect(alert.ringing, isTrue);
    expect(find.text('#AB12CD'), findsOneWidget);
    // Each dish on its own line, with its count and a photo (a drawn plate
    // when the item has none).
    expect(find.text('Jollof rice'), findsOneWidget);
    expect(find.text('2×'), findsOneWidget);
    expect(find.text('Kelewele'), findsOneWidget);
    expect(find.byType(FoodPhoto), findsNWidgets(2));
    expect(find.text('Paid'), findsOneWidget);
    expect(find.textContaining('Answer in 4:'), findsOneWidget);

    await tester.tap(find.text('#AB12CD'));
    await tester.pumpAndSettle();
    expect(find.text('Jollof rice'), findsOneWidget);
    expect(find.text('“Extra pepper”'), findsOneWidget);
    expect(find.text('With Groundnuts'), findsOneWidget);
    expect(find.text('₵55.00'), findsOneWidget);

    await tester.tap(find.text('30 min'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('accept-button')));
    await tester.pumpAndSettle();
    expect(api.calls, contains('accept:order-0000-ab12cd:30'));
    expect(alert.ringing, isFalse);

    await tester.tap(find.text('Mark ready for pickup'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('ready:order-0000-ab12cd'));
    expect(find.textContaining('Waiting for a rider'), findsOneWidget);
  });

  testWidgets('rejecting for a sold-out item switches that item off', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu], orders: [orderRow(id: 'order-1111-ff0001')]);
    await _launch(tester, api);

    await tester.tap(find.text('#FF0001'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Can't do it"));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Something is sold out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Kelewele'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-reject')));
    await tester.pumpAndSettle();

    expect(api.calls, contains('reject:order-1111-ff0001:Sold out: Kelewele'));
    expect(api.calls, contains('setItem:kelewele:-:false'));
    expect(find.textContaining('No new orders'), findsOneWidget);

    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sold out  2'), findsOneWidget);
  });

  testWidgets('a cancelled order stays on screen until dismissed', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu], orders: [
      orderRow(id: 'order-2222-c0ffee', vendorStatus: 'accepted', status: 'Cancelled'),
    ]);
    await _launch(tester, api);
    expect(find.textContaining('was cancelled. Stop making it.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining('was cancelled'), findsNothing);
  });

  testWidgets('offline pauses the buttons', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu], orders: [orderRow(id: 'order-3333-0ff1ee')]);
    await _launch(tester, api, online: false);
    expect(find.textContaining('No internet'), findsOneWidget);
    await tester.tap(find.text('#0FF1EE'));
    await tester.pumpAndSettle();
    final accept = tester.widget<FilledButton>(find.byKey(const Key('accept-button')));
    expect(accept.onPressed, isNull);
  });

  testWidgets('menu: switch an item off and change a price', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu]);
    await _launch(tester, api);
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();

    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('Sides'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byKey(const ValueKey('kelewele')), matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect(api.calls, contains('setItem:kelewele:-:false'));

    await tester.tap(find.text('₵25.00'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '28.5');
    await tester.tap(find.text('Save price'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('setItem:jollof:28.5:-'));
    expect(find.text('₵28.50'), findsOneWidget);
  });

  testWidgets('wide screens show all three stages side by side', (tester) async {
    final now = DateTime.now().toUtc();
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu], orders: [
      orderRow(id: 'a-00000-aaaaaa'),
      orderRow(id: 'b-00000-bbbbbb', vendorStatus: 'accepted', status: 'Assigned', acceptedAt: now, prep: 20),
    ]);
    await _launch(tester, api);
    tester.view.physicalSize = const Size(2400, 1600);
    tester.view.devicePixelRatio = 2;
    await tester.pumpAndSettle();
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('#AAAAAA'), findsOneWidget);
    expect(find.text('#BBBBBB'), findsOneWidget);
    expect(find.text('Mark ready'), findsOneWidget);
  });

  testWidgets('fits a small phone (360 x 740) with the order open', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu], orders: [orderRow(id: 'order-4444-5ma11e', notes: 'Call when outside')]);
    await _launch(tester, api);
    tester.view.physicalSize = const Size(720, 1480);
    tester.view.devicePixelRatio = 2;
    await tester.pumpAndSettle();
    await tester.tap(find.text('#5MA11E'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('accept-button')), findsOneWidget);
  });
}
