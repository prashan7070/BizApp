import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/floating_nav_bar.dart';

/// Hosts the four main tabs and the floating liquid-glass navigation bar.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _destinations = [
    NavDestination(Icons.home_outlined, 'Home', activeIcon: Icons.home_rounded),
    NavDestination(Icons.people_outline_rounded, 'Customers',
        activeIcon: Icons.people_alt_rounded),
    NavDestination(Icons.bar_chart_outlined, 'Analytics',
        activeIcon: Icons.bar_chart_rounded),
    NavDestination(Icons.grid_view_outlined, 'More',
        activeIcon: Icons.grid_view_rounded),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final simple = ref.watch(simpleNavBarProvider);
    return AppScaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: FloatingNavBar(
        destinations: _destinations,
        index: shell.currentIndex,
        simple: simple,
        onTap: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}
