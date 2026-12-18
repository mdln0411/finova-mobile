import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes/app_destinations.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/list_section.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../company/domain/company.dart';
import '../../company/presentation/company_form_page.dart';

/// Menu: profil perusahaan di paling atas, lalu semua fitur satu per baris.
class MenuPage extends StatelessWidget {
  const MenuPage({super.key, this.company});

  /// Null sesaat ketika data perusahaan belum siap.
  final CompanyContext? company;

  // Warna ikon yang diputar bergantian untuk setiap baris menu.
  static const _colors = [
    AppColors.primary,
    AppColors.mint,
    AppColors.purple,
    AppColors.orange,
    AppColors.pink,
    AppColors.sky,
  ];

  // Menyusun kartu perusahaan lalu daftar menu dari AppDestination; menu undangan hanya untuk Manager.
  @override
  Widget build(BuildContext context) {
    final current = company;
    final isManager = current?.role == CompanyRole.manager;
    final items = <Widget>[
      if (current != null)
        _CompanyCard(
          key: const ValueKey('menu-company-profile'),
          company: current,
        ),
      if (isManager)
        NavCard(
          key: const ValueKey('menu-invite-finance'),
          icon: Icons.group_add_rounded,
          color: AppColors.mint,
          title: 'Undang tim Finance',
          subtitle: 'Ajak rekan mencatat transaksi bersama Anda.',
          onTap: () => context.push('/company/invitations'),
        ),
      for (final (i, destination) in AppDestination.values.indexed)
        NavCard(
          key: ValueKey('menu-${destination.name}'),
          icon: destination.icon,
          color: _colors[i % _colors.length],
          title: destination.label,
          subtitle: destination.description,
          onTap: () => context.push(destination.path),
        ),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: [
        const PageHeader(
          title: 'Ruang kerja Anda',
          subtitle: 'Semua kebutuhan keuangan, dalam satu tempat.',
          icon: Icons.grid_view_rounded,
        ),
        const SizedBox(height: 20),
        for (final (i, item) in items.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          FadeSlideIn(delay: staggerDelay(i), child: item),
        ],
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

/// Kartu profil perusahaan: logo, nama, jenis usaha, dan peran.
class _CompanyCard extends StatelessWidget {
  const _CompanyCard({super.key, required this.company});
  final CompanyContext company;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Profil perusahaan',
    child: Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: AppColors.heroGradient,
          borderRadius: BorderRadius.circular(listCardRadius),
          boxShadow: softShadow(),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(listCardRadius),
          onTap: () => context.push('/company/profile'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: CompanyLogo.of(company.company, size: 56),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        company.company.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${company.company.businessType} · '
                        '${company.role.label}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Lihat profil perusahaan',
                        style: TextStyle(
                          color: Color(0xFFFFE27A),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
