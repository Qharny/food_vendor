import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:food_vendor/main.dart';
import 'package:food_vendor/models/opening_hours.dart';
import 'package:food_vendor/models/review.dart';
import 'package:food_vendor/screens/hours_screen.dart';
import 'package:food_vendor/services/local_store.dart';
import 'package:food_vendor/state/connection.dart';
import 'package:food_vendor/state/reviews_state.dart';

import 'fake_api.dart';

// Mon 08:00-21:00, Fri 18:00-02:00 (into Saturday), Sunday closed.
final week = OpeningHours.fromJson({
  'mon': {'open': '08:00', 'close': '21:00'},
  'fri': {'open': '18:00', 'close': '02:00'},
  'sun': null,
})!;

Review review(String id, double rating, {String? item, String? comment, int daysAgo = 0}) => Review(
      id: id,
      rating: rating,
      reviewerName: 'Kofi',
      foodItemId: item,
      comment: comment,
      createdAt: DateTime.now().subtract(Duration(days: daysAgo)),
    );

Future<FakeVendorApi> launchOnStore(WidgetTester tester, {FakeVendorApi? api}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  api ??= FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu]);
  await tester.pumpWidget(VendorApp(
    api: api,
    connection: Connection(const Stream.empty()),
    alert: FakeAlert(),
    keepAwake: false,
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Store'));
  await tester.pumpAndSettle();
  return api;
}

void main() {
  group('OpeningHours', () {
    test('matches the backend: spans, overnight tails, closed days', () {
      // Same cases as the SQL test of _hours_open_at.
      final cases = {
        DateTime(2026, 12, 7, 7, 59): false,
        DateTime(2026, 12, 7, 8, 0): true,
        DateTime(2026, 12, 7, 20, 59): true,
        DateTime(2026, 12, 7, 21, 0): false,
        DateTime(2026, 12, 11, 17, 59): false,
        DateTime(2026, 12, 11, 23, 30): true,
        DateTime(2026, 12, 12, 1, 59): true,
        DateTime(2026, 12, 12, 2, 0): false,
        DateTime(2026, 12, 13, 12, 0): false,
      };
      cases.forEach((at, open) => expect(week.isOpenAt(at), open, reason: '$at'));
    });

    test('finds the next opening or closing, across midnight and days', () {
      expect(week.nextChange(DateTime(2026, 12, 7, 6, 0)), (at: DateTime(2026, 12, 7, 8, 0), opens: true));
      expect(week.nextChange(DateTime(2026, 12, 7, 12, 0)), (at: DateTime(2026, 12, 7, 21, 0), opens: false));
      // Monday night: next is Friday's opening.
      expect(week.nextChange(DateTime(2026, 12, 7, 22, 0)), (at: DateTime(2026, 12, 11, 18, 0), opens: true));
      // Saturday 00:30, still open from Friday: closes at 2am.
      expect(week.nextChange(DateTime(2026, 12, 12, 0, 30)), (at: DateTime(2026, 12, 12, 2, 0), opens: false));
      expect(const OpeningHours({}).nextChange(DateTime(2026, 12, 7)), isNull);
      // Late on a day with nothing left to open: the search steps to the
      // next calendar midnight (on a 25-hour DST day, adding 24 hours never
      // got there and the store screen hung).
      final sundayOnly = OpeningHours({7: const DayHours(600, 1200)});
      expect(sundayOnly.nextChange(DateTime(2026, 11, 1, 23, 0)), (at: DateTime(2026, 11, 8, 10, 0), opens: true));
    });

    test('round-trips the backend shape and summarises the week', () {
      final back = OpeningHours.fromJson(week.toJson())!;
      expect(back.on(1), const DayHours(480, 1260));
      expect(back.on(5)!.overnight, isTrue);
      expect(back.on(7), isNull);
      expect(week.toJson()['tue'], isNull);
      // intl puts a narrow no-break space before AM/PM.
      expect(hoursSummary(OpeningHours.starter)!.replaceAll('\u202f', ' '), 'Mon–Sat 8:00 AM – 9:00 PM');
      expect(hoursSummary(const OpeningHours({})), isNull);
    });
  });

  group('ReviewsState', () {
    test('averages, spreads and filters reviews, and keeps them offline', () async {
      final cache = LocalStore.memory();
      final api = FakeVendorApi(menu: [...sampleMenu])
        ..reviews = [
          review('a', 5, comment: 'Fast and hot'),
          review('b', 4, item: 'jollof'),
          review('c', 1, item: 'kelewele', comment: 'Cold'),
          review('d', 2, item: 'gone-dish'),
        ];
      final state = ReviewsState(api, 'store-1', cache: cache);
      await state.load(['jollof', 'kelewele']);
      expect(state.reviews.map((r) => r.id), ['a', 'b', 'c']);
      expect(state.average, closeTo(10 / 3, 0.001));
      expect(state.counts, {1: 1, 2: 0, 3: 0, 4: 1, 5: 1});
      state.setFilter(ReviewFilter.low);
      expect(state.filtered.map((r) => r.id), ['c']);
      state.setFilter(ReviewFilter.shop);
      expect(state.filtered.map((r) => r.id), ['a']);

      api.failNext = Exception('SocketException: Network is unreachable');
      final again = ReviewsState(api, 'store-1', cache: cache);
      await again.load(['jollof', 'kelewele']);
      expect(again.reviews, hasLength(3));
      expect(again.loadError, isNotNull);
    });
  });

  testWidgets('set opening hours and let Mo Tsɔmi open and close the shop', (tester) async {
    final api = await launchOnStore(tester);
    expect(find.textContaining('Not set'), findsOneWidget);

    await tester.tap(find.text('Opening hours'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auto-open')));
    await tester.pump();
    expect(tester.widget<Switch>(find.byKey(const Key('auto-open'))).value, isTrue);
    // Starts from Mon–Sat 8 to 9, Sunday closed. Close Saturday, open Sunday.
    await tester.scrollUntilVisible(find.byKey(const Key('day-6')), 200);
    await tester.tap(find.byKey(const Key('day-6')));
    await tester.pump();
    await tester.scrollUntilVisible(find.byKey(const Key('day-7')), 200);
    await tester.tap(find.byKey(const Key('day-7')));
    await tester.pump();
    await tester.tap(find.text('Save hours'));
    await tester.pumpAndSettle();

    expect(api.calls, contains('setHours'));
    expect(api.store.autoOpen, isTrue);
    expect(api.store.openingHours!.on(6), isNull);
    expect(api.store.openingHours!.on(7), const DayHours(480, 1260));
    expect(
      find.byWidgetPredicate((w) =>
          w is Text && w.data?.replaceAll('\u202f', ' ') == 'Mon–Fri 8:00 AM – 9:00 PM, Sun 8:00 AM – 9:00 PM'),
      findsOneWidget,
    );
    expect(find.textContaining('by itself'), findsOneWidget);
  });

  testWidgets('leaving with unsaved hours asks first', (tester) async {
    await launchOnStore(tester);
    await tester.tap(find.text('Opening hours'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-1')));
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Customer reviews'), findsOneWidget);
  });

  testWidgets('customer reviews show the average, the dish and the comment', (tester) async {
    final api = FakeVendorApi(signedInAs: '+233241234567', menu: [...sampleMenu])
      ..reviews = [
        review('a', 5, comment: 'Fast and hot', daysAgo: 2),
        review('b', 2, item: 'jollof', comment: 'Too salty today'),
      ];
    await launchOnStore(tester, api: api);
    await tester.tap(find.text('Customer reviews'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('review-average')), findsOneWidget);
    expect(find.text('3.5'), findsOneWidget);
    expect(find.text('2 reviews'), findsOneWidget);
    expect(find.text('Too salty today'), findsOneWidget);
    expect(find.text('Jollof rice'), findsOneWidget);
    expect(find.text('About your shop'), findsOneWidget);
    expect(find.text('2 days ago'), findsOneWidget);

    await tester.tap(find.text('Low ratings  1'));
    await tester.pumpAndSettle();
    expect(find.text('Fast and hot'), findsNothing);
    expect(find.text('Too salty today'), findsOneWidget);
  });

  testWidgets('no reviews yet explains where they come from', (tester) async {
    await launchOnStore(tester);
    await tester.tap(find.text('Customer reviews'));
    await tester.pumpAndSettle();
    expect(find.text('No reviews yet'), findsOneWidget);
  });
}
