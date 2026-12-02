import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/security/lock_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/brand_assets.dart';

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.background,
    required this.asset,
    required this.kicker,
    required this.headlineLines,
    required this.body,
  });

  final Color background;
  final String asset;
  final String kicker;
  final List<String> headlineLines;
  final String body;
}

const _pages = [
  _OnboardingPageData(
    background: Color(0xFFFFD43B),
    asset: BrandAssets.onboardingStock,
    kicker: 'Sales & stock',
    headlineLines: ['SELL FASTER,', 'STOCK SMARTER'],
    body:
        'Scan items, create invoices in seconds and watch your stock update on its own.',
  ),
  _OnboardingPageData(
    background: Color(0xFFC65FD0),
    asset: BrandAssets.onboardingMoney,
    kicker: 'Money & reports',
    headlineLines: ['KNOW YOUR', 'NUMBERS DAILY'],
    body: 'Profit, expenses and who owes you money, all in one clear view.',
  ),
  _OnboardingPageData(
    background: Color(0xFF8DE63C),
    asset: BrandAssets.onboardingSecurity,
    kicker: 'Private & secure',
    headlineLines: ['YOUR DATA', 'STAYS YOURS'],
    body:
        'Locked with your PIN and fingerprint and encrypted on your own phone.',
  ),
];

/// First-launch onboarding (and optional Settings replay) matching the
/// 3-page Stage O design and motion spec.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({
    super.key,
    this.onFinished,
    this.isReplay = false,
  });

  /// Optional override for widget tests or replay mode.
  final VoidCallback? onFinished;
  final bool isReplay;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with TickerProviderStateMixin {
  final _pageController = PageController();
  double _pageOffset = 0;
  int _index = 0;
  bool _completing = false;
  bool _ctaPressed = false;

  late final AnimationController _heroPopCtrl;
  late final AnimationController _floatCtrl;
  late final AnimationController _accentCtrl;
  late final AnimationController _arcCtrl;
  late final AnimationController _textStaggerCtrl;
  late final AnimationController _ctaPulseCtrl;
  late final AnimationController _exitCtrl;

  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _pageController.addListener(_onScroll);

    _heroPopCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
      value: 1,
    );
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
    _accentCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
    );
    _arcCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
      value: 1,
    );
    _textStaggerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: 1,
    );
    _ctaPulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
    _exitCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce != _reduceMotion) {
      _reduceMotion = reduce;
      if (reduce) {
        _floatCtrl.stop();
        _accentCtrl.stop();
        _heroPopCtrl.value = 1;
        _arcCtrl.value = 1;
        _textStaggerCtrl.value = 1;
      } else {
        _startAmbientLoops();
        _playPageSettle();
      }
    } else if (!reduce && !_floatCtrl.isAnimating) {
      _startAmbientLoops();
      _playPageSettle();
    }
  }

  void _startAmbientLoops() {
    _floatCtrl.repeat(reverse: true);
    _accentCtrl.repeat(reverse: true);
  }

  void _playPageSettle() {
    if (_reduceMotion) {
      _heroPopCtrl.value = 1;
      _arcCtrl.value = 1;
      _textStaggerCtrl.value = 1;
      return;
    }
    _heroPopCtrl.forward(from: 0);
    _arcCtrl.forward(from: 0);
    _textStaggerCtrl.forward(from: 0);
  }

  void _onScroll() {
    if (!_pageController.hasClients) return;
    final page = _pageController.page;
    if (page != null && page != _pageOffset) {
      setState(() => _pageOffset = page);
    }
  }

  @override
  void dispose() {
    _pageController.removeListener(_onScroll);
    _pageController.dispose();
    _heroPopCtrl.dispose();
    _floatCtrl.dispose();
    _accentCtrl.dispose();
    _arcCtrl.dispose();
    _textStaggerCtrl.dispose();
    _ctaPulseCtrl.dispose();
    _exitCtrl.dispose();
    super.dispose();
  }

  Color _interpolatedBackground() {
    final clamped = _pageOffset.clamp(0.0, (_pages.length - 1).toDouble());
    final low = clamped.floor();
    final high = clamped.ceil();
    final t = clamped - low;
    return Color.lerp(_pages[low].background, _pages[high].background, t) ??
        _pages[low].background;
  }

  void _onPageChanged(int i) {
    if (_index == i) return;
    setState(() => _index = i);
    HapticFeedback.lightImpact();
    _playPageSettle();
    if (i == _pages.length - 1 && !_reduceMotion) {
      _ctaPulseCtrl.forward(from: 0);
    }
  }

  Future<void> _complete() async {
    if (_completing) return;
    _completing = true;

    if (!_reduceMotion) {
      await _exitCtrl.forward();
    }

    if (!mounted) return;
    if (widget.onFinished != null) {
      widget.onFinished!();
      return;
    }
    if (!widget.isReplay) {
      await ref.read(securityServiceProvider).setOnboardingDone();
      ref.read(lockProvider.notifier).finishOnboarding();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _next() {
    if (_index < _pages.length - 1) {
      _pageController.nextPage(
        duration: _reduceMotion
            ? const Duration(milliseconds: 150)
            : const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
    } else {
      _complete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = _interpolatedBackground();
    final last = _index == _pages.length - 1;
    final page = _pages[_index];

    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _index > 0) {
          _pageController.previousPage(
            duration: _reduceMotion
                ? const Duration(milliseconds: 150)
                : const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
          );
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: bg,
          body: AnimatedBuilder(
            animation: _exitCtrl,
            builder: (context, child) {
              final exitT = Curves.easeOutCubic.transform(_exitCtrl.value);
              return Opacity(
                opacity: 1 - exitT,
                child: Transform.translate(
                  offset: Offset(0, -18 * exitT),
                  child: child,
                ),
              );
            },
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxHeight < 660;
                  final narrow = constraints.maxWidth < 345;
                  final heroHeight =
                      (constraints.maxHeight * (compact ? 0.34 : 0.41))
                          .clamp(150.0, 300.0);
                  final sidePad = narrow ? 20.0 : 28.0;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: heroHeight + (compact ? 12 : 28),
                        child: PageView.builder(
                          controller: _pageController,
                          itemCount: _pages.length,
                          onPageChanged: _onPageChanged,
                          itemBuilder: (_, i) {
                            final delta = i - _pageOffset;
                            final dist = delta.abs().clamp(0.0, 1.0);
                            return _HeroStage(
                              pageIndex: i,
                              asset: _pages[i].asset,
                              delta: delta,
                              dist: dist,
                              width: constraints.maxWidth,
                              heroHeight: heroHeight,
                              reduceMotion: _reduceMotion,
                              heroPopCtrl: _heroPopCtrl,
                              floatCtrl: _floatCtrl,
                              accentCtrl: _accentCtrl,
                              arcCtrl: _arcCtrl,
                            );
                          },
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onHorizontalDragEnd: (details) {
                            final v = details.primaryVelocity ?? 0;
                            if (v < -250 && _index < _pages.length - 1) {
                              _next();
                            } else if (v > 250 && _index > 0) {
                              _pageController.previousPage(
                                duration: _reduceMotion
                                    ? const Duration(milliseconds: 150)
                                    : const Duration(milliseconds: 300),
                                curve: Curves.easeOutCubic,
                              );
                            }
                          },
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: sidePad),
                            child: SingleChildScrollView(
                              physics: const BouncingScrollPhysics(),
                              child: _StaggeredTextBlock(
                                page: page,
                                compact: compact,
                                narrow: narrow,
                                reduceMotion: _reduceMotion,
                                controller: _textStaggerCtrl,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          sidePad,
                          8,
                          sidePad,
                          compact ? 14 : 22,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: last && narrow ? 0 : (narrow ? 56 : 72),
                              child: last
                                  ? null
                                  : Align(
                                      alignment: Alignment.centerLeft,
                                      child: TextButton(
                                        onPressed: _complete,
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppColors.ink,
                                          minimumSize: const Size(48, 48),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6),
                                        ),
                                        child: const Text(
                                          'Skip',
                                          maxLines: 1,
                                          overflow: TextOverflow.clip,
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ),
                            ),
                            Expanded(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (var i = 0; i < _pages.length; i++)
                                    AnimatedContainer(
                                      duration: _reduceMotion
                                          ? Duration.zero
                                          : const Duration(milliseconds: 200),
                                      curve: Curves.easeOutCubic,
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 4),
                                      width: i == _index ? 24 : 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: i == _index
                                            ? AppColors.ink
                                            : AppColors.ink
                                                .withValues(alpha: 0.30),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Flexible(
                              flex: 2,
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: AnimatedBuilder(
                                  animation: _ctaPulseCtrl,
                                  builder: (context, child) {
                                    final p = _ctaPulseCtrl.value;
                                    final pulse = _reduceMotion
                                        ? 1.0
                                        : 1.0 +
                                            math.sin(p * math.pi) * 0.045;
                                    final pressScale =
                                        _ctaPressed ? 0.96 : 1.0;
                                    return Transform.scale(
                                      scale: pulse * pressScale,
                                      child: child,
                                    );
                                  },
                                  child: Listener(
                                    onPointerDown: (_) =>
                                        setState(() => _ctaPressed = true),
                                    onPointerCancel: (_) =>
                                        setState(() => _ctaPressed = false),
                                    onPointerUp: (_) =>
                                        setState(() => _ctaPressed = false),
                                    child: ElevatedButton(
                                      onPressed: _next,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor: AppColors.ink,
                                        elevation: 0,
                                        shadowColor: Colors.transparent,
                                        minimumSize: Size(
                                            last ? (narrow ? 104 : 132) : 84,
                                            52),
                                        padding: EdgeInsets.symmetric(
                                            horizontal: narrow ? 14 : 22),
                                        shape: const StadiumBorder(),
                                        textStyle: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      child: AnimatedSwitcher(
                                        duration:
                                            const Duration(milliseconds: 160),
                                        child: FittedBox(
                                          key: ValueKey(last),
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                              last ? 'Get started' : 'Next'),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroStage extends StatelessWidget {
  const _HeroStage({
    required this.pageIndex,
    required this.asset,
    required this.delta,
    required this.dist,
    required this.width,
    required this.heroHeight,
    required this.reduceMotion,
    required this.heroPopCtrl,
    required this.floatCtrl,
    required this.accentCtrl,
    required this.arcCtrl,
  });

  final int pageIndex;
  final String asset;
  final double delta;
  final double dist;
  final double width;
  final double heroHeight;
  final bool reduceMotion;
  final AnimationController heroPopCtrl;
  final AnimationController floatCtrl;
  final AnimationController accentCtrl;
  final AnimationController arcCtrl;

  @override
  Widget build(BuildContext context) {
    final parallaxX = reduceMotion ? 0.0 : delta * width * 0.25;
    final swipeScale = reduceMotion ? 1.0 : (1.0 - dist * 0.08);
    final swipeOpacity = (1.0 - dist * 0.45).clamp(0.0, 1.0);
    final artWidth = (width * 0.82).clamp(220.0, 310.0);

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: Listenable.merge([accentCtrl, arcCtrl]),
              builder: (context, _) {
                return CustomPaint(
                  painter: _AccentPainter(
                    pageIndex: pageIndex,
                    delta: reduceMotion ? 0.0 : delta,
                    loopT: reduceMotion ? 0.5 : accentCtrl.value,
                    arcT: reduceMotion ? 1.0 : arcCtrl.value,
                    reduceMotion: reduceMotion,
                  ),
                );
              },
            ),
          ),
        ),
        AnimatedBuilder(
          animation: Listenable.merge([heroPopCtrl, floatCtrl]),
          builder: (context, child) {
            final popT = reduceMotion
                ? 1.0
                : Curves.easeOutBack.transform(heroPopCtrl.value);
            final popScale = reduceMotion ? 1.0 : (0.92 + 0.08 * popT);
            final floatY = reduceMotion
                ? 0.0
                : math.sin(floatCtrl.value * math.pi) * 6.0 - 3.0;
            return Opacity(
              opacity: swipeOpacity,
              child: Transform.translate(
                offset: Offset(parallaxX, floatY),
                child: Transform.scale(
                  scale: swipeScale * popScale,
                  child: child,
                ),
              ),
            );
          },
          child: SizedBox(
            width: artWidth,
            height: heroHeight,
            child: BrandAssets.illustration(
              asset,
              width: artWidth,
              height: heroHeight,
            ),
          ),
        ),
      ],
    );
  }
}

class _StaggeredTextBlock extends StatelessWidget {
  const _StaggeredTextBlock({
    required this.page,
    required this.compact,
    required this.narrow,
    required this.reduceMotion,
    required this.controller,
  });

  final _OnboardingPageData page;
  final bool compact;
  final bool narrow;
  final bool reduceMotion;
  final AnimationController controller;

  Widget _stagger(double start, double end, Widget child) {
    if (reduceMotion) return child;
    final anim = CurvedAnimation(
      parent: controller,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (context, c) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - anim.value)),
          child: c,
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final headlineSize = narrow ? 28.0 : (compact ? 30.0 : 34.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(height: compact ? 6 : 14),
        _stagger(
          0.0,
          0.62,
          Text(
            page.kicker,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: AppColors.ink.withValues(alpha: 0.70),
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < page.headlineLines.length; i++)
          _stagger(
            0.15 + i * 0.15,
            (0.75 + i * 0.15).clamp(0.0, 1.0),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                page.headlineLines[i],
                style: AppTypography.heading(
                  fontSize: headlineSize,
                  fontWeight: FontWeight.w700,
                  height: 1.02,
                  color: AppColors.ink,
                ).copyWith(letterSpacing: -0.34),
              ),
            ),
          ),
        SizedBox(height: compact ? 10 : 14),
        _stagger(
          0.42,
          1.0,
          Text(
            page.body,
            style: TextStyle(
              fontSize: 14.5,
              height: 1.45,
              color: AppColors.ink.withValues(alpha: 0.78),
            ),
          ),
        ),
      ],
    );
  }
}

class _AccentPainter extends CustomPainter {
  const _AccentPainter({
    required this.pageIndex,
    required this.delta,
    required this.loopT,
    required this.arcT,
    required this.reduceMotion,
  });

  final int pageIndex;
  final double delta;
  final double loopT;
  final double arcT;
  final bool reduceMotion;

  @override
  bool shouldRepaint(covariant _AccentPainter oldDelegate) =>
      oldDelegate.pageIndex != pageIndex ||
      oldDelegate.delta != delta ||
      oldDelegate.loopT != loopT ||
      oldDelegate.arcT != arcT;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final shiftSlow = delta * w * 0.6;
    final shiftFast = delta * w * 1.35;
    final dotPulse =
        reduceMotion ? 1.0 : 1.0 + math.sin(loopT * math.pi * 2) * 0.08 + 0.07;
    final rotAngle =
        reduceMotion ? 0.25 : (loopT - 0.5) * (40 * math.pi / 180) + 0.25;

    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14;

    final inkPaint = Paint()..color = AppColors.ink;
    final arcPaint = Paint()
      ..color = AppColors.ink.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    if (pageIndex == 0) {
      canvas.drawCircle(
        Offset(w * 0.06 + shiftSlow, h * 0.28),
        w * 0.16,
        ringPaint,
      );
      _drawDashedArc(
        canvas,
        Rect.fromCircle(
            center: Offset(w * 0.05 + shiftSlow, h * 0.95), radius: w * 0.20),
        -math.pi * 0.55,
        math.pi * 0.35 * arcT,
        arcPaint,
      );
      canvas.drawCircle(
        Offset(w * 0.80 + shiftFast, h * 0.15),
        7.5 * dotPulse,
        inkPaint,
      );
      _drawRotatedSquare(
        canvas,
        Offset(w * 0.87 + shiftFast, h * 0.72),
        12,
        rotAngle,
        inkPaint,
      );
    } else if (pageIndex == 1) {
      canvas.drawCircle(
        Offset(w * 0.88 + shiftSlow, h * 0.84),
        w * 0.16,
        ringPaint,
      );
      canvas.drawCircle(
        Offset(w * 0.14 + shiftFast, h * 0.15),
        9 * dotPulse,
        Paint()..color = const Color(0xFFFFD43B),
      );
      canvas.drawCircle(
        Offset(w * 0.86 + shiftFast, h * 0.19),
        4 * dotPulse,
        Paint()..color = Colors.white,
      );
      _drawRotatedSquare(
        canvas,
        Offset(w * 0.14 + shiftFast, h * 0.68),
        12,
        rotAngle,
        inkPaint,
      );
    } else {
      canvas.drawCircle(
        Offset(w * 0.04 + shiftSlow, h * 0.66),
        w * 0.17,
        ringPaint,
      );
      _drawDashedArc(
        canvas,
        Rect.fromCircle(
            center: Offset(w * 0.68 + shiftSlow, h * 0.26), radius: w * 0.18),
        -math.pi * 0.75,
        math.pi * 0.55 * arcT,
        arcPaint,
      );
      _drawRotatedSquare(
        canvas,
        Offset(w * 0.84 + shiftFast, h * 0.22),
        12,
        rotAngle,
        inkPaint,
      );
      canvas.drawCircle(
        Offset(w * 0.85 + shiftFast, h * 0.72),
        7 * dotPulse,
        Paint()..color = const Color(0xFFFFD43B).withValues(alpha: 0.9),
      );
    }
  }

  void _drawRotatedSquare(
    Canvas canvas,
    Offset center,
    double size,
    double angle,
    Paint paint,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.drawRect(
      Rect.fromCenter(center: Offset.zero, width: size, height: size),
      paint,
    );
    canvas.restore();
  }

  void _drawDashedArc(
    Canvas canvas,
    Rect rect,
    double startAngle,
    double sweepAngle,
    Paint paint,
  ) {
    if (sweepAngle.abs() < 0.01) return;
    const steps = 10;
    final step = sweepAngle / steps;
    for (var i = 0; i < steps; i += 2) {
      canvas.drawArc(rect, startAngle + step * i, step * 0.9, false, paint);
    }
  }
}
