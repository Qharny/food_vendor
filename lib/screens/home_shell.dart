import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/store_info.dart';
import '../models/vendor_order.dart';
import '../services/local_store.dart';
import '../services/order_alert.dart';
import '../services/push_service.dart';
import '../services/vendor_api.dart';
import '../state/inbox_state.dart';
import '../state/menu_state.dart';
import '../state/orders_state.dart';
import '../state/reviews_state.dart';
import '../state/sales_state.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/offline_banner.dart';
import 'menu_screen.dart';
import 'orders_screen.dart';
import 'sales_screen.dart';
import 'setup_screen.dart';
import 'store_screen.dart';

/// The signed-in app: Orders, Menu and Store tabs, the new-order alert,
/// and the screen kept awake so the board stays visible on the counter.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.storeId, this.alert, this.keepAwake = true});

  final String storeId;

  /// Injected in tests; a real [OrderAlert] otherwise.
  final OrderAlert? alert;
  final bool keepAwake;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

const _salesTab = 2;

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  late final OrdersState _orders;
  late final MenuState _menu;
  late final SalesState _sales;
  late final ReviewsState _reviews;
  late final InboxState _inbox;
  late final OrderAlert _alert;
  late final Timer _storeRefresh;
  late final StreamSubscription<String?> _notificationTaps;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    final api = context.read<VendorApi>();
    final cache = context.read<LocalStore>();
    _orders = OrdersState(api, widget.storeId, cache: cache)..start();
    _menu = MenuState(api, widget.storeId, cache: cache)..load();
    // Fetched when the Sales tab is first opened, not on every launch.
    _sales = SalesState(api, widget.storeId, cache: cache);
    // Fetched when the reviews screen opens.
    _reviews = ReviewsState(api, widget.storeId, cache: cache);
    // The bell on the board needs the unread count from the start.
    _inbox = InboxState(api)..start();
    _alert = widget.alert ?? OrderAlert();
    _orders.addListener(_syncAlert);
    WidgetsBinding.instance.addObserver(this);
    if (widget.keepAwake) WakelockPlus.enable();
    // Picks up Mo Tsɔmi's side: probation ending, an automatic close or a pause.
    _storeRefresh = Timer.periodic(const Duration(minutes: 2), (_) => context.read<Session>().refreshStore());
    // A tapped phone notification is about an order or the store: show the board.
    _notificationTaps = PushService.instance.opened.listen((_) {
      if (_tab != 0 && mounted) setState(() => _tab = 0);
    });
  }

  void _syncAlert() {
    if (_orders.ringing && !_alert.ringing) {
      _alert.start();
      // Bring the board to the front so the new order is in view.
      if (_tab != 0 && mounted) setState(() => _tab = 0);
    } else if (!_orders.ringing && _alert.ringing) {
      _alert.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The live connection may have dropped while the app was away.
    if (state == AppLifecycleState.resumed) {
      _orders.refresh();
      _menu.load();
      _inbox.load();
      if (_tab == _salesTab) _sales.load();
      context.read<Session>().refreshStore();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _storeRefresh.cancel();
    _notificationTaps.cancel();
    _orders.removeListener(_syncAlert);
    _orders.dispose();
    _menu.dispose();
    _sales.dispose();
    _reviews.dispose();
    _inbox.dispose();
    _alert.stop();
    if (widget.alert == null) _alert.dispose();
    if (widget.keepAwake) WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _orders),
        ChangeNotifierProvider.value(value: _menu),
        ChangeNotifierProvider.value(value: _sales),
        ChangeNotifierProvider.value(value: _reviews),
        ChangeNotifierProvider.value(value: _inbox),
      ],
      child: Builder(builder: (context) {
        // A new store sets up first; the order board comes once it's live.
        final draft = context.select<Session, bool>((s) => s.store?.status == StoreStatus.draft);
        if (draft) return const SetupScreen();
        final incoming = context.select<OrdersState, int>((o) => o.at(OrderStage.incoming).length);
        final soldOut = context.select<MenuState, int>((m) => m.soldOutCount);
        return Scaffold(
          body: Column(
            children: [
              const OfflineBanner(),
              Expanded(
                child: IndexedStack(
                  index: _tab,
                  children: const [OrdersScreen(), MenuScreen(), SalesScreen(), StoreScreen()],
                ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) {
              if (i == _salesTab) _sales.load();
              setState(() => _tab = i);
            },
            destinations: [
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: incoming > 0,
                  label: Text('$incoming'),
                  backgroundColor: AppColors.brandInk,
                  child: const Icon(Icons.receipt_long_outlined),
                ),
                selectedIcon: const Icon(Icons.receipt_long),
                label: 'Orders',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: soldOut > 0,
                  label: Text('$soldOut'),
                  backgroundColor: AppColors.closed,
                  child: const Icon(Icons.restaurant_menu_outlined),
                ),
                selectedIcon: const Icon(Icons.restaurant_menu),
                label: 'Menu',
              ),
              const NavigationDestination(
                icon: Icon(Icons.insights_outlined),
                selectedIcon: Icon(Icons.insights),
                label: 'Sales',
              ),
              const NavigationDestination(
                icon: Icon(Icons.storefront_outlined),
                selectedIcon: Icon(Icons.storefront),
                label: 'Store',
              ),
            ],
          ),
        );
      }),
    );
  }
}
