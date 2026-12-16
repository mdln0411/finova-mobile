import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/list_section.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../company/application/company_controller.dart';
import '../../company/domain/company.dart';
import '../../company/presentation/company_form_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.auth,
    required this.company,
    this.companyController,
  });
  final AuthController auth;
  final CompanyContext company;
  final CompanyController? companyController;

  static const appVersion = '1.0.0';

  void _showInfo(BuildContext context, String title, List<String> points) =>
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, point) in points.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    '${i + 1}. $point',
                    style: const TextStyle(height: 1.45),
                  ),
                ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([auth, ?companyController]),
    builder: (context, _) {
      final current = companyController?.context ?? company;
      final isManager = current.role == CompanyRole.manager;
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          const PageHeader(
            title: 'Pengaturan',
            subtitle: 'Akun, perusahaan, dan bantuan Finova.',
            icon: Icons.tune_rounded,
            color: AppColors.purple,
          ),
          const SizedBox(height: 20),
          FadeSlideIn(
            delay: const Duration(milliseconds: 80),
            child: _AccountCard(
              name: auth.profile?.displayName,
              email: auth.profile?.email ?? auth.user?.email ?? '',
              role: current.role.label,
            ),
          ),
          const SizedBox(height: 24),
          const SectionLabel('Perusahaan'),
          ListGroup(
            children: [
              NavRow(
                key: const ValueKey('settings-company-profile'),
                icon: Icons.apartment_rounded,
                title: 'Profil perusahaan',
                subtitle: current.company.name,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CompanyLogo.of(current.company, size: 32),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.muted,
                    ),
                  ],
                ),
                onTap: () => context.push('/company/profile'),
              ),
              if (isManager)
                NavRow(
                  key: const ValueKey('settings-invite'),
                  icon: Icons.group_add_rounded,
                  color: AppColors.mint,
                  title: 'Undang tim Finance',
                  subtitle: 'Kirim undangan dan kelola anggota.',
                  onTap: () => context.push('/company/invitations'),
                ),
              NavRow(
                icon: Icons.account_balance_wallet_rounded,
                color: AppColors.sky,
                title: 'Rekening Kas & Bank',
                subtitle: 'Saldo tiap rekening dan e-wallet.',
                onTap: () => context.push('/accounts'),
              ),
              NavRow(
                icon: Icons.account_tree_rounded,
                color: AppColors.orange,
                title: 'Kategori akun',
                subtitle: 'Bagan akun untuk pengelompokan transaksi.',
                onTap: () => context.push('/categories'),
              ),
              NavRow(
                icon: Icons.hub_rounded,
                color: AppColors.purple,
                title: 'Cost center',
                subtitle: 'Divisi, proyek, atau cabang.',
                onTap: () => context.push('/cost-centers'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const SectionLabel('Bantuan'),
          ListGroup(
            children: [
              NavRow(
                icon: Icons.notifications_active_rounded,
                color: AppColors.orange,
                title: 'Pengingat jatuh tempo',
                subtitle: 'Cara kerja notifikasi piutang dan utang.',
                onTap: () => _showInfo(context, 'Pengingat jatuh tempo', [
                  'Finova memberi notifikasi untuk piutang dan utang yang '
                      'jatuh tempo dalam 7 hari atau sudah terlambat.',
                  'Pengingat juga muncul di Beranda.',
                  'Pastikan izin notifikasi Finova aktif di pengaturan HP.',
                ]),
              ),
              NavRow(
                icon: Icons.menu_book_rounded,
                color: AppColors.mint,
                title: 'Panduan singkat',
                subtitle: 'Alur mencatat sampai laporan.',
                onTap: () => _showInfo(context, 'Panduan singkat', [
                  'Catat pemasukan/pengeluaran di Transaksi. Foto struk agar '
                      'AI mengisi form otomatis.',
                  'Transaksi berstatus Menunggu sampai disetujui Manager.',
                  'Hanya transaksi disetujui yang masuk saldo, buku besar, '
                      'dan laporan.',
                  'Catat tagihan pelanggan di Piutang dan kewajiban ke '
                      'pemasok di Utang.',
                ]),
              ),
              NavRow(
                icon: Icons.info_rounded,
                color: AppColors.primary,
                title: 'Tentang Finova',
                subtitle: 'Versi $appVersion',
                onTap: () => _showInfo(context, 'Tentang Finova', [
                  'Finova membantu usaha kecil mencatat keuangan dengan '
                      'persetujuan Manager.',
                  'Versi aplikasi $appVersion.',
                ]),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (auth.actionMessage != null)
            AuthMessage(message: auth.actionMessage!),
          OutlinedButton.icon(
            onPressed: auth.busy ? null : auth.signOut,
            icon: auth.busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout_rounded),
            label: const Text('Keluar dari akun'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.all(16),
              foregroundColor: AppColors.pink,
              side: const BorderSide(color: AppColors.pink, width: 1.4),
            ),
          ),
        ],
      );
    },
  );
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.name,
    required this.email,
    required this.role,
  });
  final String? name;
  final String email;
  final String role;

  @override
  Widget build(BuildContext context) {
    final trimmed = name?.trim() ?? '';
    final initial = trimmed.isEmpty
        ? null
        : trimmed.characters.first.toUpperCase();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(listCardRadius),
        border: Border.all(color: AppColors.border),
        boxShadow: softShadow(),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              gradient: AppColors.heroGradient,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: initial == null
                ? const Icon(Icons.person_rounded, color: Colors.white)
                : Text(
                    initial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trimmed.isEmpty ? 'Pengguna Finova' : trimmed,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  'Peran: $role',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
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
