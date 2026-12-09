import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';

/// Bayangan berlapis: satu lebar dan lembut, satu tipis dan dekat, agar kartu
/// terasa terangkat tanpa terlihat berat.
const dashboardShadow = [
  BoxShadow(color: Color(0x1A3B5BFD), blurRadius: 24, offset: Offset(0, 10)),
  BoxShadow(color: Color(0x0D3B5BFD), blurRadius: 4, offset: Offset(0, 1)),
];

/// Kartu putih terangkat khusus dashboard.
class DashboardPanel extends StatelessWidget {
  const DashboardPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.color = Colors.white,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;

  static final _radius = BorderRadius.circular(24);

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: _radius,
      boxShadow: dashboardShadow,
    ),
    child: Material(
      color: color,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: _radius,
        side: BorderSide(color: AppColors.border.withValues(alpha: .5)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// Blok abu-abu pengganti konten saat data dimuat.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
    this.color = const Color(0xFFE9ECFB),
  });
  final double? width;
  final double height;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}
