import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/finova_card.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../company/application/company_controller.dart';
import '../../company/domain/company.dart';
import '../../company/presentation/company_form_page.dart';
import '../../company/presentation/svg_logo_picker.dart';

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

  Future<void> _changeLogo(BuildContext context) async {
    final controller = companyController;
    if (controller == null) return;
    final result = await pickSvgLogo();
    if (result.error != null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result.error!)));
      }
      return;
    }
    if (result.svg != null) await controller.updateLogo(result.svg);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([auth, ?companyController]),
    builder: (context, _) => SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(
            title: 'Pengaturan',
            subtitle: 'Akun yang terhubung dengan Finova.',
            icon: Icons.tune_rounded,
            color: AppColors.purple,
          ),
          const SizedBox(height: 20),
          FadeSlideIn(
            delay: const Duration(milliseconds: 80),
            child: FinovaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Avatar(name: auth.profile?.displayName),
                  const SizedBox(height: 16),
                  Text(
                    auth.profile?.displayName ?? 'Pengguna Finova',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    auth.profile?.email ?? auth.user?.email ?? '',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 16),
                  CompanyLogo(svg: company.company.logoSvg),
                  const SizedBox(height: 12),
                  Text(
                    '${company.company.name} · ${company.role.label}\n'
                    'Mata uang IDR. Data keuangan belum tersedia.',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (company.role == CompanyRole.manager) ...[
            if (companyController?.message != null) ...[
              const SizedBox(height: 16),
              AuthMessage(message: companyController!.message!),
            ],
            if (companyController != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: companyController!.busy
                    ? null
                    : () => _changeLogo(context),
                icon: const Icon(Icons.upload_file_rounded),
                label: const Text('Ganti logo (SVG)'),
              ),
              if (company.company.logoSvg != null)
                TextButton(
                  onPressed: companyController!.busy
                      ? null
                      : () => companyController!.updateLogo(null),
                  child: const Text('Hapus logo'),
                ),
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => context.push('/company/invitations'),
              icon: const Icon(Icons.group_add_rounded),
              label: const Text('Undang tim Finance'),
            ),
          ],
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
            style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16)),
          ),
        ],
      ),
    ),
  );
}

/// Avatar bulat bergradasi berisi inisial nama pengguna.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name});
  final String? name;

  @override
  Widget build(BuildContext context) {
    final trimmed = name?.trim() ?? '';
    final initial = trimmed.isEmpty
        ? null
        : trimmed.characters.first.toUpperCase();
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        shape: BoxShape.circle,
        boxShadow: softShadow(),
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
    );
  }
}
