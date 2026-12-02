import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Period selector from the reference ("Today / Week / Month / Year").
/// Use [onDark] when placing it on a black card.
class PillTabs extends StatelessWidget {
  const PillTabs({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.onDark = false,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final selectedBg =
        (onDark || dark) ? Colors.white : AppColors.ink;
    final selectedFg =
        (onDark || dark) ? AppColors.ink : Colors.white;
    final idleFg = onDark
        ? Colors.white70
        : (dark ? AppColors.darkMuted : AppColors.muted);

    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: i == index,
              label: labels[i],
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: reduced
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  height: 40,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? selectedBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          i == index ? FontWeight.w600 : FontWeight.w500,
                      color: i == index ? selectedFg : idleFg,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
