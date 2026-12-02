import 'package:bizapp/core/database/app_database.dart';
import 'package:bizapp/core/providers.dart';
import 'package:bizapp/core/security/security_service.dart';
import 'package:bizapp/core/theme/app_colors.dart';
import 'package:bizapp/core/theme/app_theme.dart';
import 'package:bizapp/core/widgets/floating_nav_bar.dart';
import 'package:bizapp/core/widgets/moonstone_backdrop.dart';
import 'package:bizapp/features/home/home_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _testDestinations = [
  NavDestination(Icons.home_outlined, 'Home', activeIcon: Icons.home_rounded),
  NavDestination(Icons.people_outline_rounded, 'Customers',
      activeIcon: Icons.people_alt_rounded),
  NavDestination(Icons.bar_chart_outlined, 'Analytics',
      activeIcon: Icons.bar_chart_rounded),
  NavDestination(Icons.grid_view_outlined, 'More',
      activeIcon: Icons.grid_view_rounded),
];

void main() {
  testWidgets(
      'Selected nav icon uses AppColors.navActive and tapping a tab switches index',
      (tester) async {
    var currentIndex = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            extendBody: true,
            body: Center(child: Text('Tab $currentIndex')),
            bottomNavigationBar: FloatingNavBar(
              destinations: _testDestinations,
              index: currentIndex,
              onTap: (i) => setState(() => currentIndex = i),
            ),
          ),
        ),
      ),
    );

    final homeIcon = tester.widget<Icon>(find.byIcon(Icons.home_rounded));
    expect(homeIcon.color, AppColors.navActive);
    final customersIcon =
        tester.widget<Icon>(find.byIcon(Icons.people_outline_rounded));
    expect(customersIcon.color, AppColors.ink.withValues(alpha: 0.78));
    expect(find.byType(BackdropFilter), findsOneWidget);

    await tester.tap(find.byIcon(Icons.bar_chart_outlined));
    await tester.pump(const Duration(milliseconds: 300));
    expect(currentIndex, 2);
    expect(find.text('Tab 2'), findsOneWidget);
    final analyticsIcon =
        tester.widget<Icon>(find.byIcon(Icons.bar_chart_rounded));
    expect(analyticsIcon.color, AppColors.navActive);
  });

  testWidgets('High-contrast fallback renders solid bar without blur',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(highContrast: true),
          child: Scaffold(
            body: const SizedBox.shrink(),
            bottomNavigationBar: FloatingNavBar(
              destinations: _testDestinations,
              index: 0,
              onTap: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('Dark mode theme and FloatingNavBar render cleanly',
      (tester) async {
    final darkTheme = buildDarkAppTheme();
    expect(darkTheme.brightness, Brightness.dark);
    expect(darkTheme.scaffoldBackgroundColor, AppColors.darkBg);

    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: Scaffold(
          body: const SizedBox.shrink(),
          bottomNavigationBar: FloatingNavBar(
            destinations: _testDestinations,
            index: 1,
            onTap: (_) {},
          ),
        ),
      ),
    );
    final selectedIcon =
        tester.widget<Icon>(find.byIcon(Icons.people_alt_rounded));
    expect(selectedIcon.color, AppColors.lime);
  });

  testWidgets(
      'MoonstoneBackdrop builds with reduced motion on and off and disposes cleanly',
      (tester) async {
    MoonstoneBackdrop.resetSessionEntrance();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 160,
            child: MoonstoneBackdrop(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byType(MoonstoneBackdrop), findsOneWidget);

    // Unmount and verify no running tickers remain.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    // Reduced motion mode renders static full SVG without error.
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: SizedBox(
              width: 320,
              height: 160,
              child: MoonstoneBackdrop(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(MoonstoneBackdrop), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'HomeScreen Revenue card text stays left of moonstone and has no overflow at 320x640 / 130%',
      (tester) async {
    MoonstoneBackdrop.resetSessionEntrance();
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          securityServiceProvider.overrideWithValue(SecurityService()),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: const Scaffold(body: HomeScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('REVENUE'), findsOneWidget);
    expect(find.byType(MoonstoneBackdrop), findsOneWidget);

    final revRect = tester.getRect(find.text('REVENUE'));
    final moonstoneBox = tester.getRect(find.byType(MoonstoneBackdrop));
    // Moonstone positioned child starts at >= 52% of card width, well clear of REVENUE label.
    expect(revRect.left, lessThan(moonstoneBox.center.dx));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    await db.close();
  });
}
