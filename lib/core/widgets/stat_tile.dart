import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../utils/money.dart';

/// Small grey KPI tile ("72% +9% / Workload").
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.value,
    required this.label,
    this.deltaPct,
  });

  final String value;
  final String label;
  final double? deltaPct;

  @override
  Widget build(BuildContext context) {
    final up = (deltaPct ?? 0) >= 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.tile,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              if (deltaPct != null) ...[
                const SizedBox(width: 4),
                Text(
                  deltaLabel(deltaPct!),
                  style: TextStyle(
                    fontSize: 11,
                    color: up ? AppColors.positive : AppColors.negative,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
    );
  }
}
