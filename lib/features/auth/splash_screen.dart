import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/brand_assets.dart';

/// Animated cold-start splash screen shown on every app launch while
/// opening the encrypted database and checking lock/onboarding state.
class SplashScreen<T> extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.onInit,
    required this.onReady,
    this.minDuration = const Duration(milliseconds: 900),
  });

  final Future<T> Function() onInit;
  final void Function(T result) onReady;
  final Duration minDuration;

  @override
  State<SplashScreen<T>> createState() => _SplashScreenState<T>();
}

class _SplashScreenState<T> extends State<SplashScreen<T>>
    with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _ringCtrl;
  late final AnimationController _dotsCtrl;
  late final AnimationController _exitCtrl;

  bool _reduceMotion = false;
  bool _failed = false;
  bool _exiting = false;
  int _runId = 0;

  @override
  void initState() {
    super.initState();
    _introCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _ringCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _dotsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _exitCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    final firstRun = _runId == 0;
    if (reduce != _reduceMotion || firstRun) {
      _reduceMotion = reduce;
      if (reduce) {
        _ringCtrl.stop();
        _dotsCtrl.stop();
        _introCtrl.duration = const Duration(milliseconds: 150);
        if (!_introCtrl.isCompleted) _introCtrl.forward(from: 0);
      } else {
        _introCtrl.duration = const Duration(milliseconds: 700);
        if (firstRun) {
          _introCtrl.forward(from: 0);
          _ringCtrl.repeat();
          _dotsCtrl.repeat();
        }
      }
      if (firstRun) {
        _startInit();
      }
    }
  }

  Future<void> _startInit() async {
    final id = ++_runId;
    if (_failed && mounted) setState(() => _failed = false);

    try {
      final minWait = Future<void>.delayed(widget.minDuration);
      final result = await widget.onInit();
      await minWait;
      if (!mounted || id != _runId) return;

      _exiting = true;
      await _exitCtrl.animateTo(
        1,
        duration: _reduceMotion
            ? const Duration(milliseconds: 150)
            : const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
      if (!mounted || id != _runId) return;
      widget.onReady(result);
    } catch (_) {
      if (!mounted || id != _runId) return;
      setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _runId++;
    _introCtrl.dispose();
    _ringCtrl.dispose();
    _dotsCtrl.dispose();
    _exitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.ink,
        body: AnimatedBuilder(
          animation: _exitCtrl,
          builder: (context, child) {
            final t = _exitCtrl.value;
            final scale = _reduceMotion ? 1.0 : (1.0 + 0.04 * t);
            return Opacity(
              opacity: 1.0 - t,
              child: Transform.scale(scale: scale, child: child),
            );
          },
          child: SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 5),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 180,
                        height: 180,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (!_reduceMotion && !_failed) ...[
                              _PulseRing(
                                controller: _ringCtrl,
                                startDelay: 0.0,
                                maxOpacity: 0.35,
                              ),
                              _PulseRing(
                                controller: _ringCtrl,
                                startDelay: 0.22,
                                maxOpacity: 0.15,
                              ),
                            ],
                            AnimatedBuilder(
                              animation: _introCtrl,
                              builder: (context, child) {
                                if (_reduceMotion) {
                                  return Opacity(
                                    opacity: _introCtrl.value,
                                    child: child,
                                  );
                                }
                                final t = (_introCtrl.value / (450 / 700))
                                    .clamp(0.0, 1.0);
                                final scale = 0.85 +
                                    0.15 * Curves.easeOutBack.transform(t);
                                return Opacity(
                                  opacity: Curves.easeOut.transform(t),
                                  child: Transform.scale(
                                    scale: scale,
                                    child: child,
                                  ),
                                );
                              },
                              child: BrandAssets.mark(size: 86),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      AnimatedBuilder(
                        animation: _introCtrl,
                        builder: (context, child) {
                          if (_reduceMotion) {
                            return Opacity(
                              opacity: _introCtrl.value,
                              child: child,
                            );
                          }
                          const start = 300 / 700;
                          final t = ((_introCtrl.value - start) / (1 - start))
                              .clamp(0.0, 1.0);
                          final eased = Curves.easeOutCubic.transform(t);
                          return Opacity(
                            opacity: eased,
                            child: Transform.translate(
                              offset: Offset(0, 12 * (1 - eased)),
                              child: child,
                            ),
                          );
                        },
                        child: Text(
                          'BizApp',
                          style: AppTypography.heading(
                            fontSize: 30,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(flex: 4),
                if (_failed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          "We couldn't open your workspace safely. Please try again.",
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _exiting ? null : _startInit,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.lime,
                            foregroundColor: AppColors.ink,
                            minimumSize: const Size(160, 48),
                          ),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  )
                else
                  _LoadingDots(
                    controller: _dotsCtrl,
                    reduceMotion: _reduceMotion,
                  ),
                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PulseRing extends StatelessWidget {
  const _PulseRing({
    required this.controller,
    required this.startDelay,
    required this.maxOpacity,
  });

  final AnimationController controller;
  final double startDelay;
  final double maxOpacity;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final raw = (controller.value - startDelay) % 1.0;
          final t = Curves.easeOut.transform(raw);
          final scale = 1.0 + 0.6 * t;
          final opacity = maxOpacity * (1.0 - t);
          return Transform.scale(
            scale: scale,
            child: Container(
              width: 108,
              height: 108,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.lime.withValues(alpha: opacity),
                  width: 1.4,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LoadingDots extends StatelessWidget {
  const _LoadingDots({
    required this.controller,
    required this.reduceMotion,
  });

  final AnimationController controller;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (controller.value - i * 0.2) % 1.0;
            final wave = reduceMotion
                ? 0.5
                : (0.5 + 0.5 * math.sin(phase * math.pi * 2));
            final opacity = reduceMotion ? 0.6 : (0.28 + 0.72 * wave);
            final scale = reduceMotion ? 1.0 : (0.85 + 0.25 * wave);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Transform.scale(
                scale: scale,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.lime.withValues(alpha: opacity),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
