import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/finova_card.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../application/dashboard_controller.dart';
import '../../company/domain/company.dart';
import '../../company/presentation/company_form_page.dart';
import '../../ledger/domain/ledger_repository.dart';
import '../../receivables/domain/receivables_repository.dart';
import '../domain/dashboard_snapshot.dart';
import 'widgets/activity_chart.dart';
import 'widgets/dashboard_panel.dart';
import 'widgets/recent_transaction_tile.dart';
import 'widgets/summary_card.dart';

/// Beranda: saldo kas, arus kas bulan berjalan, piutang, dan transaksi
/// terbaru. Semua dihitung di memori dari transaksi `approved`.
class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.company,
    required this.ledgerRepository,
    required this.chartRepository,
    required this.receivablesRepository,
    this.userName,
  });
  final CompanyContext company;
  final LedgerRepository ledgerRepository;
  final ChartOfAccountsRepository chartRepository;
  final ReceivablesRepository receivablesRepository;
  final String? userName;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late final _controller = DashboardController(
    ledgerRepository: widget.ledgerRepository,
    chartRepository: widget.chartRepository,
    receivablesRepository: widget.receivablesRepository,
    companyId: widget.company.company.id,
    bookkeepingStartDate: widget.company.company.bookkeepingStartDate,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => _DashboardView(
      company: widget.company,
      userName: widget.userName,
      snapshot: _controller.snapshot,
      loading: _controller.loading,
      error: _controller.loadError,
      onRetry: _controller.retry,
      onPreviousMonth: _controller.canGoPrevious
          ? _controller.previousMonth
          : null,
      onNextMonth: _controller.canGoNext ? _controller.nextMonth : null,
    ),
  );
}

class _DashboardView extends StatelessWidget {
  const _DashboardView({
    required this.company,
    required this.userName,
    required this.snapshot,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onPreviousMonth,
    required this.onNextMonth,
  });
  final CompanyContext company;
  final String? userName;
  final DashboardSnapshot? snapshot;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback? onPreviousMonth;
  final VoidCallback? onNextMonth;

  String _caption(String ready) => loading
      ? 'Memuat data…'
      : error != null
      ? 'Data belum tersedia'
      : ready;

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    return SingleChildScrollView(
      key: const PageStorageKey('dashboard'),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(company: company),
          const SizedBox(height: 28),
          Text(
            'Halo, ${userName ?? 'Pengguna Finova'} 👋',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6),
          ),
          const SizedBox(height: 6),
          const Text(
            'Mari lihat kabar keuangan bisnis Anda.',
            style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Pill(icon: Icons.verified_user_outlined, label: 'Pembukuan IDR'),
              Text(
                '${company.role.label} · Anggota aktif',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 16),
            AuthMessage(message: error!),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ],
          const SizedBox(height: 18),
          _BalanceCard(snapshot: s, loading: loading),
          const SizedBox(height: 28),
          const SectionHeading(title: 'Ringkasan keuangan'),
          const SizedBox(height: 8),
          _PeriodSelector(
            label: s?.period ?? '',
            onPrevious: loading || s == null ? null : onPreviousMonth,
            onNext: loading || s == null ? null : onNextMonth,
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 620
                  ? 4
                  : (constraints.maxWidth < 280 ||
                            MediaQuery.textScalerOf(context).scale(1) > 1.4
                        ? 1
                        : 2);
              final width =
                  (constraints.maxWidth - (columns - 1) * 12) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: width,
                    child: SummaryCard(
                      label: 'Pemasukan',
                      amount: s?.income,
                      loading: loading,
                      caption: _caption(s?.period ?? ''),
                      icon: Icons.south_west_rounded,
                      accent: AppColors.primary,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: SummaryCard(
                      label: 'Pengeluaran',
                      amount: s?.expense,
                      loading: loading,
                      caption: _caption(s?.period ?? ''),
                      icon: Icons.north_east_rounded,
                      accent: AppColors.pink,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: SummaryCard(
                      label: 'Piutang',
                      amount: s?.receivables,
                      loading: loading,
                      caption: _caption(
                        s == null || s.receivableCount == 0
                            ? 'Semua tagihan lunas'
                            : '${s.receivableCount} tagihan belum lunas',
                      ),
                      icon: Icons.call_received_rounded,
                      accent: const Color(0xFFB7791F),
                      onTap: () => context.push('/receivables'),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: SummaryCard(
                      label: 'Utang',
                      amount: null,
                      caption: 'Modul utang belum tersedia',
                      icon: Icons.call_made_rounded,
                      accent: AppColors.muted,
                      onTap: () => context.push('/payables'),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          SectionHeading(
            title: 'Aktivitas keuangan',
            action: 'Laporan',
            onTap: () => context.push('/reports'),
          ),
          const SizedBox(height: 8),
          ActivityChart(
            activity: s?.activity ?? const [],
            period: s?.period,
            loading: loading,
          ),
          const SizedBox(height: 28),
          const SectionHeading(title: 'Akses cepat'),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns =
                  constraints.maxWidth < 280 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.4
                  ? 2
                  : 4;
              final width =
                  (constraints.maxWidth - (columns - 1) * 10) / columns;
              Widget tile(
                String label,
                IconData icon,
                Color color,
                VoidCallback onTap,
              ) => SizedBox(
                width: width,
                child: _QuickAction(
                  label: label,
                  icon: icon,
                  color: color,
                  onTap: onTap,
                ),
              );
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  tile(
                    'Kas & Bank',
                    Icons.account_balance_wallet_outlined,
                    AppColors.primary,
                    () => context.push('/accounts'),
                  ),
                  tile(
                    'Piutang',
                    Icons.call_received_rounded,
                    const Color(0xFFB7791F),
                    () => context.push('/receivables'),
                  ),
                  tile(
                    'Utang',
                    Icons.call_made_rounded,
                    AppColors.pink,
                    () => context.push('/payables'),
                  ),
                  tile(
                    'Semua menu',
                    Icons.grid_view_rounded,
                    AppColors.muted,
                    () => context.go('/menu'),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          SectionHeading(
            title: 'Transaksi terbaru',
            action: 'Lihat semua',
            onTap: () => context.go('/transactions'),
          ),
          const SizedBox(height: 8),
          DashboardPanel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: _RecentList(snapshot: s, loading: loading, error: error),
          ),
          const SizedBox(height: 16),
          const Text(
            'Saldo dan arus kas hanya dari transaksi yang sudah disetujui. '
            'Tanda — berarti data belum tersedia, bukan saldo nol.',
            style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _RecentList extends StatelessWidget {
  const _RecentList({
    required this.snapshot,
    required this.loading,
    required this.error,
  });
  final DashboardSnapshot? snapshot;
  final bool loading;
  final String? error;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Column(
        children: [
          for (var i = 0; i < 3; i++)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: [
                  SkeletonBox(width: 42, height: 42, radius: 14),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(width: 150, height: 12),
                        SizedBox(height: 8),
                        SkeletonBox(width: 90, height: 10),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    final items = snapshot?.recentTransactions ?? const [];
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 8),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.receipt_long_outlined,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              error != null
                  ? 'Transaksi belum dapat dimuat.'
                  : 'Belum ada transaksi yang disetujui.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (final (i, tx) in items.indexed) ...[
          if (i > 0) const Divider(height: 1, color: AppColors.border),
          RecentTransactionTile(transaction: tx),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.company});
  final CompanyContext company;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: dashboardShadow,
        ),
        child: CompanyLogo(svg: company.company.logoSvg, size: 40),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'finova',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
            Text(
              company.company.name,
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      ),
      DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: dashboardShadow,
        ),
        child: IconButton.filled(
          tooltip: 'Pengaturan',
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.text,
          ),
          onPressed: () => context.push('/settings'),
          icon: const Icon(Icons.tune_rounded, size: 21),
        ),
      ),
    ],
  );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.primary.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.primary),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
        ),
      ],
    ),
  );
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.snapshot, required this.loading});
  final DashboardSnapshot? snapshot;
  final bool loading;

  static const _deep = Color(0xFF1E3A8A);
  static const _radius = 26.0;

  String get _note => loading
      ? 'Memuat saldo kas & bank…'
      : snapshot == null
      ? 'Belum ada data saldo kas & bank'
      : snapshot!.hasCashAccounts
      ? 'Dari transaksi yang sudah disetujui'
      : 'Akun Kas/Bank belum tersedia';

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final showAmount = s != null && s.hasCashAccounts;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_radius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3B82F6), AppColors.primary, _deep],
          stops: [0, .45, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: .32),
            blurRadius: 28,
            offset: const Offset(0, 14),
          ),
          BoxShadow(
            color: _deep.withValues(alpha: .18),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_radius),
        child: Stack(
          children: [
            // Lingkaran dekoratif untuk kedalaman.
            Positioned(
              right: -40,
              top: -50,
              child: _Glow(size: 170, alpha: .12),
            ),
            Positioned(
              right: 40,
              bottom: -70,
              child: _Glow(size: 140, alpha: .08),
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.account_balance_wallet_outlined,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Total saldo kas & bank',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppColors.yellow,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.yellow.withValues(alpha: .6),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (loading)
                    SkeletonBox(
                      width: 200,
                      height: 34,
                      color: Colors.white.withValues(alpha: .18),
                    )
                  else
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        showAmount ? formatRupiah(s.cashBalance) : '—',
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                            ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    _note,
                    style: const TextStyle(
                      color: Color(0xFFDBEAFE),
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _FlowChip(
                        icon: Icons.south_west_rounded,
                        label: 'Masuk bulan ini',
                        amount: s?.income,
                      ),
                      _FlowChip(
                        icon: Icons.north_east_rounded,
                        label: 'Keluar bulan ini',
                        amount: s?.expense,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.alpha});
  final double size;
  final double alpha;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: alpha),
    ),
  );
}

class _FlowChip extends StatelessWidget {
  const _FlowChip({
    required this.icon,
    required this.label,
    required this.amount,
  });
  final IconData icon;
  final String label;
  final int? amount;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .13),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white.withValues(alpha: .18)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: Colors.white),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: Color(0xFFDBEAFE), fontSize: 10),
              ),
              const SizedBox(height: 2),
              Text(
                amount == null ? '—' : formatRupiah(amount!),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: DashboardPanel(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    ),
  );
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({
    required this.label,
    required this.onPrevious,
    required this.onNext,
  });
  final String label;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: 'Bulan sebelumnya',
        onPressed: onPrevious,
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Expanded(
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      IconButton(
        tooltip: 'Bulan berikutnya',
        onPressed: onNext,
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );
}
