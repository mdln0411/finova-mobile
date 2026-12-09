import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import 'motion.dart';

/// Header halaman bergaya playful: kartu gradasi lembut dengan ikon
/// berwarna dan gelembung dekoratif. Muncul sekali dengan animasi.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.color = AppColors.primary,
    this.trailing,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;

  /// Konten tambahan di bawah subjudul, mis. pil jumlah.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => FadeSlideIn(
    child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.soft(color, .20), AppColors.soft(color, .06)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -24,
            top: -28,
            child: _Blob(size: 110, color: AppColors.soft(color, .16)),
          ),
          Positioned(
            right: 54,
            bottom: -18,
            child: _Blob(
              size: 44,
              color: AppColors.soft(AppColors.yellow, .45),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.6,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppColors.muted,
                          height: 1.5,
                        ),
                      ),
                      if (trailing != null) ...[
                        const SizedBox(height: 12),
                        trailing!,
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                IconBubble(icon: icon, color: color, size: 52),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Ikon di dalam kotak bulat berwarna.
class IconBubble extends StatelessWidget {
  const IconBubble({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
    this.filled = true,
  });
  final IconData icon;
  final Color color;
  final double size;

  /// `true` = latar berwarna penuh dengan ikon putih; `false` = latar pastel.
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: filled ? color : AppColors.soft(color),
      borderRadius: BorderRadius.circular(size * .34),
      boxShadow: filled ? softShadow(color) : null,
    ),
    child: Icon(icon, size: size * .5, color: filled ? Colors.white : color),
  );
}

/// Pil kecil berwarna, mis. untuk jumlah item.
class CountPill extends StatelessWidget {
  const CountPill({super.key, required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(999),
      boxShadow: softShadow(color),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
}

/// Keadaan kosong yang ramah: maskot Novi dan pesan singkat.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message, this.hint});
  final String message;
  final String? hint;

  @override
  Widget build(BuildContext context) => FadeSlideIn(
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: softShadow(),
      ),
      child: Row(
        children: [
          const FinovaMascot(size: 52),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (hint != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    hint!,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Batas jeda stagger supaya daftar panjang tidak menunggu terlalu lama.
Duration staggerDelay(int index) =>
    Duration(milliseconds: 60 * (index < 8 ? index : 8));

class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
