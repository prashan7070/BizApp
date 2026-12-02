import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';

class _Entry {
  const _Entry(this.icon, this.title, this.subtitle, [this.route]);
  final IconData icon;
  final String title;
  final String subtitle;
  final String? route; // null = planned, not built yet
}

const _entries = [
  _Entry(Icons.receipt_long_rounded, 'Sales', 'Invoices & payments', '/sales'),
  _Entry(Icons.inventory_2_rounded, 'Inventory', 'Products & stock', '/inventory'),
  _Entry(Icons.local_shipping_rounded, 'Purchases', 'Suppliers & orders',
      '/purchases'),
  _Entry(Icons.account_balance_wallet_rounded, 'Expenses', 'Bills & costs',
      '/expenses'),
  _Entry(Icons.assessment_rounded, 'Profit & loss', 'Margins & net profit',
      '/profit-loss'),
  _Entry(Icons.badge_rounded, 'Team', 'Staff & payroll', '/team'),
  _Entry(Icons.picture_as_pdf_rounded, 'Reports', 'Profit & tax PDFs',
      '/reports'),
  _Entry(Icons.history_rounded, 'Activity log', 'Who did what', '/audit'),
  _Entry(Icons.settings_rounded, 'Settings', 'Security & backup', '/settings'),
];

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          const ScreenHeader(title: 'Modules'),
          Expanded(
            child: GridView.count(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.15,
              children: [
                for (final e in _entries)
                  _ModuleTile(
                    entry: e,
                    onTap: e.route == null
                        ? () => ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(
                                    '${e.title} is coming in the next release.')))
                        : () => context.push(e.route!),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModuleTile extends StatelessWidget {
  const _ModuleTile({required this.entry, required this.onTap});
  final _Entry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final planned = entry.route == null;
    return TileCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: planned ? Colors.white : AppColors.ink,
              shape: BoxShape.circle,
            ),
            child: Icon(entry.icon,
                size: 20, color: planned ? AppColors.muted : AppColors.lime),
          ),
          const Spacer(),
          Text(entry.title,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
          Text(planned ? 'Coming soon' : entry.subtitle,
              style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
    );
  }
}
