import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class NavDestination {
  const NavDestination(this.icon, this.label, {this.activeIcon});
  final IconData icon;
  final IconData? activeIcon;
  final String label;
}

/// Liquid-glass floating bottom navigation bar with a sliding indicator pill
/// and a solid high-contrast fallback.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.destinations,
    required this.index,
    required this.onTap,
  });

  final List<NavDestination> destinations;
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final dark = AppColors.isDark(context);
    final reduce = MediaQuery.disableAnimationsOf(context);

    final shadows = [
      BoxShadow(
        color: AppColors.ink.withValues(alpha: dark ? 0.45 : 0.20),
        blurRadius: 32,
        offset: const Offset(0, 12),
      ),
      BoxShadow(
        color: AppColors.ink.withValues(alpha: dark ? 0.25 : 0.08),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
    ];

    final pillBody = LayoutBuilder(
      builder: (context, constraints) {
        final count = destinations.isEmpty ? 1 : destinations.length;
        final slotWidth = constraints.maxWidth / count;
        final indicatorLeft = slotWidth * index + (slotWidth - 60) / 2;

        return Stack(
          alignment: Alignment.centerLeft,
          children: [
            if (!highContrast) ...[
              Positioned(
                top: 0,
                left: 24,
                right: 24,
                child: Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: dark ? 0.24 : 0.90),
                ),
              ),
              Positioned(
                bottom: 0,
                left: 24,
                right: 24,
                child: Container(
                  height: 1,
                  color: Colors.white.withValues(alpha: dark ? 0.08 : 0.30),
                ),
              ),
            ],
            AnimatedPositioned(
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              left: indicatorLeft,
              top: (66 - 50) / 2,
              width: 60,
              height: 50,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.white.withValues(alpha: 0.86),
                  borderRadius: BorderRadius.circular(25),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: dark ? 0.22 : 0.95),
                      width: 1,
                    ),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.ink.withValues(alpha: dark ? 0.25 : 0.14),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < destinations.length; i++)
                  Expanded(
                    child: _Item(
                      destination: destinations[i],
                      selected: i == index,
                      dark: dark,
                      onTap: () => onTap(i),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );

    final decoration = highContrast
        ? BoxDecoration(
            color: dark
                ? AppColors.darkSurface.withValues(alpha: 0.96)
                : Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(33),
            border: Border.all(
              color: dark ? AppColors.darkLine : AppColors.line,
              width: 1,
            ),
          )
        : BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? [
                      AppColors.darkTile.withValues(alpha: 0.78),
                      AppColors.darkSurface.withValues(alpha: 0.58),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.68),
                      Colors.white.withValues(alpha: 0.44),
                    ],
            ),
            borderRadius: BorderRadius.circular(33),
            border: Border.all(
              color: Colors.white.withValues(alpha: dark ? 0.16 : 0.70),
              width: 1,
            ),
          );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: RepaintBoundary(
          child: Container(
            height: 66,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(33),
              boxShadow: shadows,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(33),
              child: highContrast
                  ? Container(
                      height: 66,
                      decoration: decoration,
                      child: pillBody,
                    )
                  : BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                      child: Container(
                        height: 66,
                        decoration: decoration,
                        child: pillBody,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.destination,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  final NavDestination destination;
  final bool selected;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = dark ? AppColors.lime : AppColors.navActive;
    final inactiveColor = dark
        ? Colors.white.withValues(alpha: 0.72)
        : AppColors.ink.withValues(alpha: 0.78);

    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      child: Tooltip(
        message: destination.label,
        child: InkResponse(
          onTap: onTap,
          radius: 30,
          child: SizedBox(
            height: 66,
            child: Center(
              child: Icon(
                selected
                    ? (destination.activeIcon ?? destination.icon)
                    : destination.icon,
                size: 24,
                color: selected ? activeColor : inactiveColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
