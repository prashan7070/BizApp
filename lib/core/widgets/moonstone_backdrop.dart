import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/brand_assets.dart';

/// Layered Sri Lankan moonstone (sandakada pahana) backdrop used exclusively
/// inside the Home Revenue card.
class MoonstoneBackdrop extends StatefulWidget {
  const MoonstoneBackdrop({super.key});

  @visibleForTesting
  static void resetSessionEntrance() {
    _MoonstoneBackdropState._sessionEntrancePlayed = false;
  }

  @override
  State<MoonstoneBackdrop> createState() => _MoonstoneBackdropState();
}

class _MoonstoneBackdropState extends State<MoonstoneBackdrop>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  // LCM(120, 90, 70, 50) = 12600 seconds so all 4 rings wrap seamlessly.
  static const _cycleSeconds = 12600;
  static bool _sessionEntrancePlayed = false;

  late final AnimationController _entranceCtrl;
  late final AnimationController _rotationCtrl;

  bool _reduceMotion = false;
  bool _tickerEnabled = true;
  bool _appActive = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 870),
      value: _sessionEntrancePlayed ? 1.0 : 0.0,
    );
    _rotationCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: _cycleSeconds),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;

    if (_reduceMotion) {
      _entranceCtrl.value = 1.0;
      _rotationCtrl.stop();
      return;
    }

    if (!_sessionEntrancePlayed) {
      _sessionEntrancePlayed = true;
      _entranceCtrl.forward(from: 0);
    } else {
      _entranceCtrl.value = 1.0;
    }

    _syncRotation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active != _appActive) {
      _appActive = active;
      _syncRotation();
    }
  }

  void _syncRotation() {
    if (_reduceMotion || !_tickerEnabled || !_appActive) {
      _rotationCtrl.stop(canceled: false);
    } else if (!_rotationCtrl.isAnimating) {
      _rotationCtrl.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _entranceCtrl.dispose();
    _rotationCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              final d = h * 1.56;
              final cx = w - 0.13 * d;
              final cy = h * 0.625;
              final left = math.max(w * 0.52, cx - d / 2);
              final top = cy - d / 2;

              if (_reduceMotion) {
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: left,
                      top: top,
                      width: d,
                      height: d,
                      child: BrandAssets.tintedSvg(
                        BrandAssets.moonstoneFull,
                        size: d,
                        color: Colors.white.withValues(alpha: 0.22),
                      ),
                    ),
                  ],
                );
              }

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: left,
                    top: top,
                    width: d,
                    height: d,
                    child: AnimatedBuilder(
                      animation:
                          Listenable.merge([_entranceCtrl, _rotationCtrl]),
                      builder: (context, _) {
                        final tSec = _rotationCtrl.value * _cycleSeconds;
                        return Stack(
                          alignment: Alignment.center,
                          children: [
                            _MoonstoneRing(
                              asset: BrandAssets.moonstoneOuter,
                              size: d,
                              opacity: 0.20,
                              staggerIndex: 0,
                              entrance: _entranceCtrl,
                              angle: 2 * math.pi * tSec / 120,
                            ),
                            _MoonstoneRing(
                              asset: BrandAssets.moonstoneScroll,
                              size: d,
                              opacity: 0.15,
                              staggerIndex: 1,
                              entrance: _entranceCtrl,
                              angle: -2 * math.pi * tSec / 90,
                            ),
                            _MoonstoneRing(
                              asset: BrandAssets.moonstonePetals,
                              size: d,
                              opacity: 0.20,
                              staggerIndex: 2,
                              entrance: _entranceCtrl,
                              angle: 2 * math.pi * tSec / 70,
                            ),
                            _MoonstoneRing(
                              asset: BrandAssets.moonstoneLotus,
                              size: d,
                              opacity: 0.28,
                              staggerIndex: 3,
                              entrance: _entranceCtrl,
                              angle: -2 * math.pi * tSec / 50,
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MoonstoneRing extends StatelessWidget {
  const _MoonstoneRing({
    required this.asset,
    required this.size,
    required this.opacity,
    required this.staggerIndex,
    required this.entrance,
    required this.angle,
  });

  final String asset;
  final double size;
  final double opacity;
  final int staggerIndex;
  final Animation<double> entrance;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final start = (staggerIndex * 90) / 870;
    final end = (start + 600 / 870).clamp(0.0, 1.0);
    final raw = ((entrance.value - start) / (end - start)).clamp(0.0, 1.0);
    final eased = Curves.easeOutCubic.transform(raw);
    final scale = 0.92 + 0.08 * eased;

    return Opacity(
      opacity: eased,
      child: Transform.scale(
        scale: scale,
        child: Transform.rotate(
          angle: angle,
          child: BrandAssets.tintedSvg(
            asset,
            size: size,
            color: Colors.white.withValues(alpha: opacity),
          ),
        ),
      ),
    );
  }
}
