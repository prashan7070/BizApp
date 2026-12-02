import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Subtle static background motif painted on top of [AppColors.bg]:
/// a soft lime radial glow in the top-right, a faint fading dot grid
/// across the top area, and thin concentric arcs in the bottom-left.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, this.strong = false});

  /// Uses a slightly stronger glow (15% vs 9%) for onboarding and lock screens.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _AppBackgroundPainter(strong: strong),
        isComplex: true,
        willChange: false,
      ),
    );
  }
}

/// Standard page scaffold that keeps [AppColors.bg] and renders [AppBackground]
/// behind the screen content without interfering with transitions.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.bottomNavigationBar,
    this.extendBody = false,
    this.strongBackground = false,
  });

  final Widget body;
  final Widget? bottomNavigationBar;
  final bool extendBody;
  final bool strongBackground;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBody: extendBody,
      bottomNavigationBar: bottomNavigationBar,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AppBackground(strong: strongBackground),
            ),
          ),
          body,
        ],
      ),
    );
  }
}

class _AppBackgroundPainter extends CustomPainter {
  const _AppBackgroundPainter({required this.strong});

  final bool strong;

  @override
  bool shouldRepaint(covariant _AppBackgroundPainter oldDelegate) =>
      oldDelegate.strong != strong;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    // 1. Soft lime radial glow in the top-right corner.
    final glowCenter = Offset(size.width * 0.94, size.height * 0.04);
    final glowRadius = size.width * 0.55;
    final glowAlpha = strong ? 0.15 : 0.09;
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.lime.withValues(alpha: glowAlpha),
          AppColors.lime.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: glowCenter, radius: glowRadius));
    canvas.drawCircle(glowCenter, glowRadius, glowPaint);

    // 2. Very faint dot grid across the top area fading out toward the middle.
    const spacing = 24.0;
    const dotRadius = 0.75; // 1.5 dp diameter
    final maxY = size.height * 0.38;
    final dotPaint = Paint();
    for (var y = spacing * 0.5; y <= maxY; y += spacing) {
      final fade = 1.0 - (y / maxY);
      dotPaint.color = AppColors.ink.withValues(alpha: 0.04 * fade);
      for (var x = spacing * 0.5; x < size.width; x += spacing) {
        canvas.drawCircle(Offset(x, y), dotRadius, dotPaint);
      }
    }

    // 3. Thin concentric arcs partly off-screen in the bottom-left corner.
    final arcCenter = Offset(-size.width * 0.08, size.height * 0.98);
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = AppColors.line.withValues(alpha: 0.60);
    for (final factor in const [0.32, 0.46, 0.60]) {
      canvas.drawCircle(arcCenter, size.width * factor, arcPaint);
    }
  }
}
