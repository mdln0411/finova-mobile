import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/finova_card.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../company/domain/company.dart';
import '../application/chart_of_accounts_controller.dart';
import '../domain/chart_account.dart';
import '../domain/chart_of_accounts_repository.dart';
import '../../../core/widgets/squircle_icon_badge.dart';

class ChartOfAccountsPage extends StatefulWidget {
  const ChartOfAccountsPage({
    super.key,
    required this.company,
    required this.repository,
  });
  final CompanyContext company;
  final ChartOfAccountsRepository repository;
  @override
  State<ChartOfAccountsPage> createState() => _ChartOfAccountsPageState();
}

class _ChartOfAccountsPageState extends State<ChartOfAccountsPage> {
  late final _controller = ChartOfAccountsController(
    widget.repository,
    companyId: widget.company.company.id,
    canInitialize: widget.company.role == CompanyRole.manager,
  );
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final controller = _controller;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          PageHeader(
            title: 'Kategori Akun',
            subtitle:
                '${widget.company.company.name} · ${widget.company.role.label}',
            icon: Icons.account_tree_rounded,
            color: AppColors.orange,
          ),
          const SizedBox(height: 16),
          const FadeSlideIn(
            delay: Duration(milliseconds: 80),
            child: FinovaCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SquircleIconBadge(
                    icon: Icons.lightbulb_rounded,
                    bgColor: AppColors.yellow,
                    size: 44,
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Fondasi pembukuan bisnis',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Pendapatan dan beban dipisahkan dari aset, liabilitas, dan ekuitas. '
                          'Pinjaman, modal, serta transfer bukan otomatis pendapatan atau beban.',
                          style: TextStyle(
                            color: AppColors.muted,
                            height: 1.6,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Semua'),
                selected: controller.filter == null,
                onSelected: (_) => controller.setFilter(null),
              ),
              for (final type in AccountType.values)
                ChoiceChip(
                  label: Text(type.label),
                  selected: controller.filter == type,
                  onSelected: (_) => controller.setFilter(type),
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (controller.loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (controller.loadError != null) ...[
            AuthMessage(message: controller.loadError!),
            OutlinedButton.icon(
              onPressed: controller.busy ? null : controller.retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ] else ...[
            if (controller.actionError != null)
              AuthMessage(message: controller.actionError!),
            if (controller.notice != null)
              AuthMessage(message: controller.notice!, isError: false),
            if (controller.canInitialize) ...[
              FilledButton.icon(
                onPressed: controller.busy
                    ? null
                    : controller.initializeDefaults,
                icon: controller.busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.playlist_add_rounded),
                label: Text(
                  controller.busy
                      ? 'Menyiapkan kategori…'
                      : 'Siapkan kategori default',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Akun yang sudah ada tidak diubah. Tombol ini juga dapat melengkapi akun default yang belum tersedia.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.muted,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 20),
            ],
            if (controller.accounts.isEmpty)
              EmptyState(
                message: (controller.canInitialize
                    ? 'Belum ada kategori akun. Siapkan daftar default untuk perusahaan Anda.'
                    : 'Belum ada kategori akun. Minta Manager menyiapkan daftar default.'),
              )
            else if (controller.visibleAccounts.isEmpty)
              const EmptyState(message: 'Belum ada akun pada kelompok ini.')
            else ...[
              Text(
                '${controller.visibleAccounts.length} akun · Saldo normal debit/kredit',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              for (final (i, account)
                  in controller.visibleAccounts.indexed) ...[
                FadeSlideIn(
                  key: ValueKey(account.code),
                  delay: staggerDelay(i),
                  child: _AccountCard(account: account),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ],
          const SizedBox(height: 20),
          const Text(
            'Kelompok akun tidak dapat dipakai untuk posting. '
            'Pencatatan transaksi dan jurnal berpasangan belum tersedia.',
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6),
          ),
        ],
      );
    },
  );
}

Color accountTypeColor(AccountType type) => switch (type) {
  AccountType.asset => AppColors.mint,
  AccountType.liability => AppColors.pink,
  AccountType.equity => AppColors.purple,
  AccountType.revenue => AppColors.primary,
  AccountType.expense => AppColors.orange,
};

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account});
  final ChartAccount account;
  @override
  Widget build(BuildContext context) {
    final color = accountTypeColor(account.type);
    return FinovaCard(
      color: account.isPosting ? Colors.white : AppColors.surface,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 64,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.code,
                  style: TextStyle(color: color, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  account.name,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.soft(color, .16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        account.type.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color.lerp(color, AppColors.text, .35),
                        ),
                      ),
                    ),
                    Text(
                      'Normal ${account.normalBalance.label}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    Text(
                      account.isPosting ? 'Akun posting' : 'Kelompok',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    if (!account.isActive)
                      const Text(
                        'Nonaktif',
                        style: TextStyle(color: AppColors.muted),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
