import 'package:flutter/material.dart';

/// Ikon seragam Finova bergaya "squircle solid": ikon putih di tengah kotak
/// berwarna penuh bersudut lembut, dengan bayangan halus senada.
///
/// Pakai ikon Material varian `_rounded` (solid), jangan `_outlined`, agar
/// semua ikon di aplikasi tampil dengan gaya yang sama.
class SquircleIconBadge extends StatelessWidget {
  const SquircleIconBadge({
    super.key,
    required this.icon,
    this.bgColor = const Color(0xFF4B6BFB),
    this.size = 48.0,
    this.showShadow = true,
  });

  final IconData icon;
  final Color bgColor;
  final double size;
  final bool showShadow;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: bgColor,
      borderRadius: BorderRadius.circular(size * 0.30),
      boxShadow: showShadow
          ? [
              BoxShadow(
                color: bgColor.withValues(alpha: 0.28),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ]
          : null,
    ),
    child: Icon(icon, size: size * 0.48, color: Colors.white),
  );
}
