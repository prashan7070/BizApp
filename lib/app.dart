import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/providers.dart';
import 'core/security/lock_controller.dart';
import 'core/security/security_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/analytics/analytics_screen.dart';
import 'features/auth/lock_screen.dart';
import 'features/auth/onboarding_screen.dart';
import 'features/customers/customer_detail_screen.dart';
import 'features/customers/customers_screen.dart';
import 'features/finance/expenses_screen.dart';
import 'features/finance/profit_loss_screen.dart';
import 'features/home/home_screen.dart';
import 'features/inventory/inventory_screen.dart';
import 'features/more/more_screen.dart';
import 'features/purchases/new_purchase_screen.dart';
import 'features/purchases/purchase_detail_screen.dart';
import 'features/purchases/purchase_orders_screen.dart';
import 'features/purchases/suppliers_screen.dart';
import 'features/reports/reports_screen.dart';
import 'features/sales/new_sale_screen.dart';
import 'features/sales/sale_detail_screen.dart';
import 'features/sales/sales_screen.dart';
import 'features/settings/audit_screen.dart';
import 'features/settings/business_profile_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/team/attendance_screen.dart';
import 'features/team/payroll_screen.dart';
import 'features/team/team_screen.dart';

final _router = GoRouter(
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
              path: '/customers', builder: (_, __) => const CustomersScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
              path: '/analytics', builder: (_, __) => const AnalyticsScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/more', builder: (_, __) => const MoreScreen()),
        ]),
      ],
    ),
    GoRoute(path: '/sales', builder: (_, __) => const SalesScreen()),
    GoRoute(path: '/sales/new', builder: (_, __) => const NewSaleScreen()),
    GoRoute(
      path: '/sales/:id',
      builder: (_, state) =>
          SaleDetailScreen(orderId: int.parse(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/customers/:id',
      builder: (_, state) => CustomerDetailScreen(
        customerId: int.parse(state.pathParameters['id']!),
      ),
    ),
    GoRoute(path: '/reports', builder: (_, __) => const ReportsScreen()),
    GoRoute(
        path: '/settings/business',
        builder: (_, __) => const BusinessProfileScreen()),
    GoRoute(path: '/inventory', builder: (_, __) => const InventoryScreen()),
    GoRoute(
        path: '/purchases', builder: (_, __) => const PurchaseOrdersScreen()),
    GoRoute(
      path: '/purchases/new',
      builder: (_, state) => NewPurchaseScreen(
        initialProductId:
            int.tryParse(state.uri.queryParameters['productId'] ?? ''),
      ),
    ),
    GoRoute(
      path: '/purchases/:id',
      builder: (_, state) => PurchaseDetailScreen(
        orderId: int.parse(state.pathParameters['id']!),
      ),
    ),
    GoRoute(path: '/suppliers', builder: (_, __) => const SuppliersScreen()),
    GoRoute(path: '/expenses', builder: (_, __) => const ExpensesScreen()),
    GoRoute(path: '/profit-loss', builder: (_, __) => const ProfitLossScreen()),
    GoRoute(path: '/team', builder: (_, __) => const TeamScreen()),
    GoRoute(
        path: '/team/attendance',
        builder: (_, __) => const AttendanceScreen()),
    GoRoute(path: '/team/payroll', builder: (_, __) => const PayrollScreen()),
    GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
    GoRoute(path: '/audit', builder: (_, __) => const AuditScreen()),
  ],
);

class BizApp extends ConsumerStatefulWidget {
  const BizApp({super.key});

  @override
  ConsumerState<BizApp> createState() => _BizAppState();
}

class _BizAppState extends ConsumerState<BizApp> with WidgetsBindingObserver {
  bool _hidden = false; // privacy cover in the app switcher
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden;
    setState(() => _hidden = away);

    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
      _maybeAutoLockOnPause();
    } else if (state == AppLifecycleState.resumed) {
      _maybeAutoLockOnResume();
    }
  }

  Future<void> _maybeAutoLockOnPause() async {
    final delay = await ref.read(securityServiceProvider).getAutoLockDelay();
    if (delay == AutoLockDelay.immediate && mounted) {
      ref.read(lockProvider.notifier).lock();
    }
  }

  Future<void> _maybeAutoLockOnResume() async {
    final pausedAt = _pausedAt;
    _pausedAt = null;
    final delay = await ref.read(securityServiceProvider).getAutoLockDelay();
    if (!mounted) return;
    if (SecurityService.shouldAutoLock(
      pausedAt: pausedAt,
      now: DateTime.now(),
      delay: delay,
    )) {
      ref.read(lockProvider.notifier).lock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(lockProvider);
    final themeMode = ref.watch(themeModeProvider);
    ref.read(securityServiceProvider).setSecureScreen(
          lock != LockStatus.unlocked,
        );
    return MaterialApp.router(
      title: 'BizApp',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      darkTheme: buildDarkAppTheme(),
      themeMode: themeMode,
      routerConfig: _router,
      builder: (context, child) {
        return Stack(
          fit: StackFit.expand,
          children: [
            child ?? const SizedBox.shrink(),
            if (lock == LockStatus.needsOnboarding)
              const OnboardingScreen()
            else if (lock != LockStatus.unlocked)
              const LockScreen(),
            if (_hidden) const Positioned.fill(child: ColoredBox(color: AppColors.ink)),
          ],
        );
      },
    );
  }
}
