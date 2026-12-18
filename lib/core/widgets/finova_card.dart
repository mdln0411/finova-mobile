import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

// Kartu standar Finova: sudut membulat 24, bayangan lembut, dan garis tepi tipis. Dipakai di hampir semua halaman.
class FinovaCard extends StatelessWidget {
  const FinovaCard({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      boxShadow: softShadow(),
    ),
    child: Material(
      color: color,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: AppColors.border.withValues(alpha: .6)),
      ),
      child: Padding(padding: padding, child: child),
    ),
  );
}

// Judul bagian (section) dengan tombol aksi opsional di kanan, mis. 'Lihat semua'.
class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.action,
    this.onTap,
  });
  final String title;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Jika ukuran teks sistem besar (aksesibilitas), judul dan tombol disusun ke bawah agar tidak overflow.
    if (MediaQuery.textScalerOf(context).scale(1) > 1.4) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (action != null)
            TextButton(onPressed: onTap, child: Text(action!)),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (action != null) TextButton(onPressed: onTap, child: Text(action!)),
      ],
    );
  }
}
