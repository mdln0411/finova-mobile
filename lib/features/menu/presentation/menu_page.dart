import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes/app_destinations.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/squircle_icon_badge.dart';

class MenuPage extends StatelessWidget {
  const MenuPage({super.key});

  static const _colors = [
    AppColors.primary,
    AppColors.mint,
    AppColors.purple,
    AppColors.orange,
    AppColors.pink,
    AppColors.sky,
  ];

  @override
  Widget build(BuildContext context) {
    final destinations = AppDestination.values;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const PageHeader(
          title: 'Ruang kerja Anda',
          subtitle: 'Semua kebutuhan keuangan, dalam satu tempat.',
          icon: Icons.grid_view_rounded,
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            // Dua kolom di HP; satu kolom bila teks diperbesar.
            final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
            final columns = large ? 1 : 2;
            const gap = 12.0;
            final width =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (i, destination) in destinations.indexed)
                  SizedBox(
                    width: width,
                    child: FadeSlideIn(
                      delay: staggerDelay(i),
                      child: _MenuTile(
                        key: ValueKey('menu-${destination.name}'),
                        destination: destination,
                        color: _colors[i % _colors.length],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        const Center(
          child: Text(
            'FINOVA  /  Keuangan lebih tertata',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({super.key, required this.destination, required this.color});
  final AppDestination destination;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Bouncy(
      onTap: () => context.push(destination.path),
      child: Container(
        constraints: const BoxConstraints(minHeight: 140),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.soft(color, .18)),
          boxShadow: softShadow(color),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SquircleIconBadge(icon: destination.icon, bgColor: color, size: 42),
            const SizedBox(height: 12),
            Text(
              destination.label,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              destination.description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
