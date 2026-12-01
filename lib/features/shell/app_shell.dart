import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/floating_nav_bar.dart';

/// Hosts the four main tabs and the floating black navigation pill.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _destinations = [
    NavDestination(Icons.home_rounded, 'Home'),
    NavDestination(Icons.people_alt_rounded, 'Customers'),
    NavDestination(Icons.bar_chart_rounded, 'Analytics'),
    NavDestination(Icons.grid_view_rounded, 'More'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: FloatingNavBar(
        destinations: _destinations,
        index: shell.currentIndex,
        onTap: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}
