import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_vendor/main.dart';
import 'package:food_vendor/models/vendor_notification.dart';
import 'package:food_vendor/screens/inbox_screen.dart';
import 'package:food_vendor/screens/order_detail_screen.dart';
import 'package:food_vendor/state/connection.dart';

import 'fake_api.dart';

Future<void> _launch(WidgetTester tester, FakeVendorApi api) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(VendorApp(
    api: api,
    connection: Connection(const Stream.empty(), initial: true),
    alert: FakeAlert(),
    keepAwake: false,
  ));
  await tester.pumpAndSettle();
}

Future<void> _openInbox(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.notifications_outlined));
  await tester.pumpAndSettle();
}

final _paused = VendorNotification(
  id: 'n-paused',
  title: 'Your store is paused',
  body: "You missed 3 orders, so customers can't see your store for now.",
  createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
);

void main() {
  testWidgets('the bell counts unread; a store notice opens in full and is read', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu])..notifications = [_paused];
    await _launch(tester, api);

    expect(find.descendant(of: find.byType(IconButton), matching: find.text('1')), findsOneWidget);
    await _openInbox(tester);
    expect(find.text('Your store is paused'), findsOneWidget);

    await tester.tap(find.text('Your store is paused'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationDetailScreen), findsOneWidget);
    expect(find.text(_paused.body), findsOneWidget);
    expect(api.calls, contains('markNotificationsRead'));

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Mark all read'), findsNothing);
  });

  testWidgets('a notice about an order on the board opens that order', (tester) async {
    final api = FakeVendorApi(
      signedInAs: '+233241234567',
      menu: [...sampleMenu],
      orders: [orderRow(id: 'order-0000-ab12cd')],
    )..notifications = [
        VendorNotification(
          id: 'n-new',
          title: 'New order',
          body: '₵45.00 order waiting. Accept it so a rider can come.',
          orderId: 'order-0000-ab12cd',
          createdAt: DateTime.now(),
        ),
      ];
    await _launch(tester, api);
    await _openInbox(tester);

    await tester.tap(find.text('New order'));
    await tester.pumpAndSettle();
    expect(find.byType(OrderDetailScreen), findsOneWidget);
    expect(find.text('#AB12CD'), findsWidgets);
  });

  testWidgets('a notice about an order no longer on the board says so', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu])
      ..notifications = [
        VendorNotification(
          id: 'n-old',
          title: 'Order cancelled',
          body: 'Order #ZZ9999 was cancelled. Stop preparing it.',
          orderId: 'order-gone',
          createdAt: DateTime.now().subtract(const Duration(days: 2)),
        ),
      ];
    await _launch(tester, api);
    await _openInbox(tester);

    await tester.tap(find.text('Order cancelled'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationDetailScreen), findsOneWidget);
    expect(find.text('This order is no longer on your board.'), findsOneWidget);
  });

  testWidgets('a notification that arrives while the list is open shows up', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu]);
    await _launch(tester, api);
    await _openInbox(tester);
    expect(find.text('No notifications yet'), findsOneWidget);

    api.pushNotification(_paused);
    await tester.pumpAndSettle();
    expect(find.text('Your store is paused'), findsOneWidget);
  });
}
