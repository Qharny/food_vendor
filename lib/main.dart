import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_shell.dart';
import 'screens/no_store_screen.dart';
import 'screens/sign_in_screen.dart';
import 'services/order_alert.dart';
import 'services/push_service.dart';
import 'services/vendor_api.dart';
import 'state/connection.dart';
import 'state/session.dart';
import 'theme.dart';
import 'widgets/status_screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final api = await SupabaseVendorApi.connect();
    runApp(VendorApp(api: api, connection: Connection.device()));
    // Phone notifications (new orders, store paused); off until Firebase is
    // set up in .env. A tap opens the app on its orders, nothing more.
    unawaited(PushService.instance.start(onOpen: (_) {}));
  } catch (e) {
    runApp(MaterialApp(
      theme: buildTheme(),
      home: MessageScreen(title: "FoodHub Vendor can't start", body: e.toString()),
    ));
  }
}

class VendorApp extends StatelessWidget {
  const VendorApp({super.key, required this.api, required this.connection, this.alert, this.keepAwake = true});

  final VendorApi api;
  final Connection connection;

  /// Test hooks: a silent alert, and no wakelock.
  final OrderAlert? alert;
  final bool keepAwake;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<VendorApi>.value(value: api),
        ChangeNotifierProvider<Connection>.value(value: connection),
        ChangeNotifierProvider(create: (_) => Session(api)),
      ],
      child: MaterialApp(
        title: 'FoodHub Vendor',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: _Gate(alert: alert, keepAwake: keepAwake),
      ),
    );
  }
}

/// Picks the screen from the sign-in state.
class _Gate extends StatelessWidget {
  const _Gate({this.alert, this.keepAwake = true});

  final OrderAlert? alert;
  final bool keepAwake;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    switch (session.phase) {
      case SessionPhase.starting:
      case SessionPhase.linking:
        return const LoadingScreen(label: 'Opening your store…');
      case SessionPhase.signedOut:
        return const SignInScreen();
      case SessionPhase.notLinked:
        return const NoStoreScreen();
      case SessionPhase.failed:
        return MessageScreen(
          title: "Couldn't open your store",
          body: session.message ?? 'Something went wrong.',
          primaryLabel: 'Try again',
          onPrimary: session.link,
          secondaryLabel: 'Sign out',
          onSecondary: session.signOut,
        );
      case SessionPhase.linked:
        // Keyed by store so a different store gets fresh state.
        return HomeShell(
          key: ValueKey(session.store!.id),
          storeId: session.store!.id,
          alert: alert,
          keepAwake: keepAwake,
        );
    }
  }
}
