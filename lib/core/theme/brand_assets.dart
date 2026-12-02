import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Single source of truth for brand logos and onboarding illustrations.
/// Swapping the underlying files in `assets/brand/` or `assets/onboarding/`
/// updates the entire app with no code changes.
class BrandAssets {
  BrandAssets._();

  static const String logoSvg = 'assets/brand/bizapp_logo.svg';
  static const String logoPng = 'assets/brand/bizapp_logo_1024.png';
  static const String markSvg = 'assets/brand/bizapp_mark.svg';
  static const String markPng = 'assets/brand/bizapp_mark_1024.png';

  static const String onboardingStock =
      'assets/onboarding/onboarding_stock.svg';
  static const String onboardingMoney =
      'assets/onboarding/onboarding_money.svg';
  static const String onboardingSecurity =
      'assets/onboarding/onboarding_security.svg';

  static const String moonstoneOuter =
      'assets/brand/moonstone/moonstone_outer.svg';
  static const String moonstoneScroll =
      'assets/brand/moonstone/moonstone_scroll.svg';
  static const String moonstonePetals =
      'assets/brand/moonstone/moonstone_petals.svg';
  static const String moonstoneLotus =
      'assets/brand/moonstone/moonstone_lotus.svg';
  static const String moonstoneFull =
      'assets/brand/moonstone/moonstone_full.svg';

  static Widget mark({double size = 84}) {
    return SvgPicture.asset(
      markSvg,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }

  static Widget logo({double size = 84}) {
    return SvgPicture.asset(
      logoSvg,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }

  static Widget illustration(String assetPath, {double? width, double? height}) {
    return SvgPicture.asset(
      assetPath,
      width: width,
      height: height,
      fit: BoxFit.contain,
    );
  }

  static Widget tintedSvg(
    String assetPath, {
    required double size,
    required Color color,
  }) {
    return SvgPicture.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}
