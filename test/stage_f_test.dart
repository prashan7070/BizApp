import 'package:bizapp/core/theme/app_theme.dart';
import 'package:bizapp/core/widgets/motion.dart';
import 'package:bizapp/features/auth/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('OnboardingScreen steps through 3 pages and completes',
      (tester) async {
    var completed = false;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: OnboardingScreen(onFinished: () => completed = true),
        ),
      ),
    );

    expect(find.text('SELL FASTER,'), findsOneWidget);
    expect(find.text('STOCK SMARTER'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('KNOW YOUR'), findsOneWidget);
    expect(find.text('NUMBERS DAILY'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('YOUR DATA'), findsOneWidget);
    expect(find.text('STAYS YOURS'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);

    await tester.tap(find.text('Get started'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(completed, isTrue);
  });

  testWidgets('AnimatedCounter respects disableAnimations', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(
            body: AnimatedCounter(
              value: 42,
              builder: (_, v) => Text('$v'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('42'), findsOneWidget);
  });

  test('buildAppTheme uses DM Sans for body and Manrope for headings/numbers', () {
    final theme = buildAppTheme();
    expect(theme.textTheme.bodyMedium?.fontFamily, startsWith('DMSans'));
    expect(theme.textTheme.headlineMedium?.fontFamily, startsWith('Manrope'));
    expect(theme.textTheme.headlineMedium?.letterSpacing, lessThan(0));
    final numStyle = AppTypography.number(fontSize: 24);
    expect(numStyle.fontFamily, startsWith('Manrope'));
    expect(numStyle.letterSpacing, lessThan(0));
    expect(numStyle.fontFeatures, contains(const FontFeature.tabularFigures()));
  });
}
