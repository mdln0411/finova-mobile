import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import 'squircle_icon_badge.dart';

/// Sudut kartu daftar: persegi panjang dengan sudut membulat sedang.
const listCardRadius = 16.0;

/// Judul kecil di atas sekelompok baris.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: AppColors.text,
      ),
    ),
  );
}

/// Kartu putih berisi beberapa baris yang dipisah garis tipis.
class ListGroup extends StatelessWidget {
  const ListGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(listCardRadius),
      border: Border.all(color: AppColors.border),
      boxShadow: softShadow(),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(listCardRadius),
      child: Material(
        color: Colors.white,
        child: Column(
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              child,
            ],
          ],
        ),
      ),
    ),
  );
}

/// Satu baris: ikon berwarna, judul, keterangan, dan panah bila bisa diketuk.
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.color = AppColors.primary,
    this.onTap,
    this.trailing,
    this.titleColor = AppColors.text,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color titleColor;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          SquircleIconBadge(
            icon: icon,
            bgColor: color,
            size: 40,
            showShadow: false,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else if (onTap != null)
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.muted,
              size: 24,
            ),
        ],
      ),
    ),
  );
}

/// Kartu satu baris yang berdiri sendiri (dipakai di Menu).
class NavCard extends StatelessWidget {
  const NavCard({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.color = AppColors.primary,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    child: ListGroup(
      children: [
        NavRow(
          icon: icon,
          title: title,
          subtitle: subtitle,
          color: color,
          onTap: onTap,
        ),
      ],
    ),
  );
}

/// Baris data label–nilai, mis. "Jenis usaha · Jasa".
class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;

  /// Kosong ditampilkan sebagai "Belum diisi".
  final String value;

  @override
  Widget build(BuildContext context) {
    final empty = value.trim().isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                const SizedBox(height: 2),
                Text(
                  empty ? 'Belum diisi' : value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: empty ? FontWeight.w500 : FontWeight.w700,
                    color: empty ? AppColors.muted : AppColors.text,
                    fontStyle: empty ? FontStyle.italic : FontStyle.normal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
