import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/security/lock_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.title,
    required this.subtitle,
    required this.palette,
  });

  final String title;
  final String subtitle;
  final List<Color> palette;
}

const _pages = [
  _OnboardingPageData(
    title: 'Turn ideas\ninto progress',
    subtitle:
        'Run sales, stock, customers, and daily cash flow from your phone with zero training.',
    palette: [
      Color(0xFFFF6B35),
      Color(0xFF8DE63C),
      Color(0xFF1F7A8C),
      Color(0xFFF7B801),
    ],
  ),
  _OnboardingPageData(
    title: 'Every number\nin one place',
    subtitle:
        'Track invoices, supplier orders, expenses, and real profit margins offline-first.',
    palette: [
      Color(0xFF2EC4B6),
      Color(0xFF8DE63C),
      Color(0xFF3A86FF),
      Color(0xFFFFBE0B),
    ],
  ),
  _OnboardingPageData(
    title: 'Bank-grade\nlocal security',
    subtitle:
        'Your records stay encrypted on this device, protected by your PIN and biometrics.',
    palette: [
      Color(0xFF8DE63C),
      Color(0xFF3F7A2B),
      Color(0xFFFF595E),
      Color(0xFF0E0E10),
    ],
  ),
];

/// First-launch onboarding matching reference screen 1: full-bleed abstract
/// colourful artwork behind a rounded white bottom sheet.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.onFinished});

  /// Optional override for widget tests.
  final VoidCallback? onFinished;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    if (widget.onFinished != null) {
      widget.onFinished!();
      return;
    }
    await ref.read(securityServiceProvider).setOnboardingDone();
    ref.read(lockProvider.notifier).finishOnboarding();
  }

  void _next() {
    if (_index < _pages.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _complete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _pages[_index];
    final last = _index == _pages.length - 1;

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: _pages.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => _AbstractArtwork(
              palette: _pages[i].palette,
              seed: i,
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 8, right: 16),
                child: TextButton(
                  onPressed: _complete,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.black26,
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Skip'),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: EdgeInsets.fromLTRB(
                24,
                28,
                24,
                MediaQuery.viewPaddingOf(context).bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    page.title,
                    style: AppTypography.heading(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      height: 1.08,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    page.subtitle,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      for (var i = 0; i < _pages.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.only(right: 6),
                          width: i == _index ? 22 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _index ? AppColors.ink : AppColors.line,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _next,
                    child: Text(last ? 'Get started' : 'Next'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AbstractArtwork extends StatelessWidget {
  const _AbstractArtwork({required this.palette, required this.seed});
  final List<Color> palette;
  final int seed;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _ArtworkPainter(palette: palette, seed: seed),
      ),
    );
  }
}

class _ArtworkPainter extends CustomPainter {
  const _ArtworkPainter({required this.palette, required this.seed});
  final List<Color> palette;
  final int seed;

  @override
  bool shouldRepaint(covariant _ArtworkPainter oldDelegate) =>
      oldDelegate.seed != seed;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette[0], palette[2], AppColors.ink],
        ).createShader(Offset.zero & size),
    );

    final blobs = [
      (Offset(size.width * (0.2 + seed * 0.12), size.height * 0.22),
          size.width * 0.55, palette[1]),
      (Offset(size.width * (0.85 - seed * 0.1), size.height * 0.35),
          size.width * 0.50, palette[3]),
      (Offset(size.width * 0.45, size.height * 0.52), size.width * 0.48,
          palette[0]),
    ];

    for (final b in blobs) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            b.$3.withValues(alpha: 0.78),
            b.$3.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: b.$1, radius: b.$2));
      canvas.drawCircle(b.$1, b.$2, paint);
    }
  }
}
