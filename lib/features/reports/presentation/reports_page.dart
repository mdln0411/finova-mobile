import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/finova_card.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../company/domain/company.dart';
import '../../cost_centers/domain/cost_center.dart';
import '../../ledger/domain/ledger_repository.dart';
import '../../payables/domain/payables_repository.dart';
import '../../receivables/domain/receivables_repository.dart';
import '../application/reports_controller.dart';
import '../data/report_pdf.dart';
import '../domain/financial_report.dart';
import '../../../core/widgets/squircle_icon_badge.dart';
import '../../../core/constants/app_icons.dart';

/// Laporan keuangan sederhana: laba rugi, neraca, arus kas, dan export PDF.
class ReportsPage extends StatefulWidget {
  const ReportsPage({
    super.key,
    required this.company,
    required this.ledgerRepository,
    required this.chartRepository,
    required this.receivablesRepository,
    required this.payablesRepository,
    this.costCentersRepository,
  });
  final CompanyContext company;
  final LedgerRepository ledgerRepository;
  final ChartOfAccountsRepository chartRepository;
  final ReceivablesRepository receivablesRepository;
  final PayablesRepository payablesRepository;
  final CostCentersRepository? costCentersRepository;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

// State laporan; ReportsController menyusun laporan dari ledger untuk periode yang dipilih.
class _ReportsPageState extends State<ReportsPage> {
  late final _controller = ReportsController(
    ledgerRepository: widget.ledgerRepository,
    chartRepository: widget.chartRepository,
    receivablesRepository: widget.receivablesRepository,
    payablesRepository: widget.payablesRepository,
    companyId: widget.company.company.id,
    costCentersRepository: widget.costCentersRepository,
  );
  bool _exporting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Pilih periode laporan (rentang tanggal).
  Future<void> _pickRange() async {
    final now = DateTime.now();
    final start = widget.company.company.bookkeepingStartDate;
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(now.year, now.month, now.day);
    DateTime local(DateTime d) => DateTime(d.year, d.month, d.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first.isAfter(last) ? last : first,
      lastDate: last,
      initialDateRange: DateTimeRange(
        start: local(_controller.from).isBefore(first)
            ? (first.isAfter(last) ? last : first)
            : local(_controller.from),
        end: local(_controller.to),
      ),
      helpText: 'Pilih periode laporan',
    );
    if (picked != null) _controller.setRange(picked.start, picked.end);
  }

  // Buat file PDF laporan, beri nama sesuai periode, lalu bagikan/simpan lewat package printing.
  Future<void> _exportPdf(FinancialReport report) async {
    setState(() => _exporting = true);
    try {
      final bytes = await buildReportPdf(
        companyName: widget.company.company.name,
        report: report,
      );
      final stamp =
          '${report.from.year}${report.from.month.toString().padLeft(2, '0')}'
          '${report.from.day.toString().padLeft(2, '0')}-'
          '${report.to.year}${report.to.month.toString().padLeft(2, '0')}'
          '${report.to.day.toString().padLeft(2, '0')}';
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'laporan-keuangan-$stamp.pdf',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF gagal dibuat. Silakan coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  // Tampilan: tombol periode & export PDF, lalu kartu ringkasan, laba rugi, neraca, arus kas, dan cost center.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final report = _controller.report;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const PageHeader(
            title: 'Laporan',
            subtitle:
                'Laba rugi, neraca, arus kas, dan cost center dari data '
                'yang sudah disetujui.',
            icon: Icons.insights_rounded,
            color: AppColors.sky,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('report-period'),
                onPressed: _pickRange,
                icon: const Icon(Icons.date_range_rounded, size: 18),
                label: Text(
                  '${formatShortDate(_controller.from)} – '
                  '${formatShortDate(_controller.to)}',
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('report-export'),
                onPressed: report == null || _exporting
                    ? null
                    : () => _exportPdf(report),
                icon: _exporting
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded, size: 18),
                label: const Text('Export PDF'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_controller.loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_controller.loadError != null) ...[
            AuthMessage(message: _controller.loadError!),
            OutlinedButton.icon(
              onPressed: _controller.retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ] else if (report != null) ...[
            FadeSlideIn(child: _HighlightCard(report: report)),
            const SizedBox(height: 16),
            FadeSlideIn(
              delay: staggerDelay(1),
              child: _IncomeCard(statement: report.incomeStatement),
            ),
            const SizedBox(height: 16),
            FadeSlideIn(
              delay: staggerDelay(2),
              child: _BalanceCard(sheet: report.balanceSheet, date: report.to),
            ),
            const SizedBox(height: 16),
            FadeSlideIn(
              delay: staggerDelay(3),
              child: _CashFlowCard(flow: report.cashFlow),
            ),
            const SizedBox(height: 16),
            FadeSlideIn(
              delay: staggerDelay(4),
              child: _CostCenterCard(statement: report.costCenters),
            ),
          ],
        ],
      );
    },
  );
}

/// Ringkasan periode: laba/rugi bersih besar, ditemani saldo kas akhir dan
/// total aset sebagai pil kecil.
class _HighlightCard extends StatelessWidget {
  const _HighlightCard({required this.report});
  final FinancialReport report;

  @override
  Widget build(BuildContext context) {
    final net = report.incomeStatement.netIncome;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: softShadow(),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -30,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            net >= 0
                                ? 'Laba bersih periode ini'
                                : 'Rugi bersih periode ini',
                            style: const TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: CountUpRupiah(
                              amount: net,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const FinovaMascot(size: 56, wave: false),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HighlightPill(
                      icon: Icons.account_balance_wallet_rounded,
                      label:
                          'Kas akhir ${formatRupiah(report.cashFlow.closingCash)}',
                    ),
                    _HighlightPill(
                      icon: Icons.account_balance_rounded,
                      label:
                          'Aset ${formatRupiah(report.balanceSheet.totalAssets)}',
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

// Pil kecil berisi label + nominal (mis. saldo kas akhir).
class _HighlightPill extends StatelessWidget {
  const _HighlightPill({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .18),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

// Kerangka kartu laporan: judul berwarna lalu isi baris-baris laporan.
class _Section extends StatelessWidget {
  const _Section({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.children,
  });
  final String title;
  final IconData icon;
  final Color color;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FinovaCard(
    child: _SectionColor(
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SquircleIconBadge(icon: icon, bgColor: color, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}

/// Meneruskan warna aksen kartu ke [_Group] dan [_Row] di dalamnya.
class _SectionColor extends InheritedWidget {
  const _SectionColor({required this.color, required super.child});
  final Color color;

  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SectionColor>()?.color ??
      AppColors.primary;

  @override
  bool updateShouldNotify(_SectionColor oldWidget) => color != oldWidget.color;
}

// Kelompok baris laporan beserta subtotalnya (mis. total pendapatan).
class _Group extends StatelessWidget {
  const _Group(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = _SectionColor.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

// Satu baris laporan: nama akun dan nominalnya.
class _Row extends StatelessWidget {
  const _Row(this.label, this.amount, {this.emphasize = false});
  final String label;
  final int amount;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: emphasize ? FontWeight.w800 : FontWeight.w500,
      color: amount < 0 && emphasize ? _danger : null,
    );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: style)),
        const SizedBox(width: 12),
        Text(formatRupiah(amount), style: style),
      ],
    );
    if (!emphasize) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: row,
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.soft(_SectionColor.of(context), .10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: row,
    );
  }
}

// Ubah daftar ReportLine menjadi baris widget; tampilkan 'Tidak ada' jika kosong.
List<Widget> _lines(List<ReportLine> items) => items.isEmpty
    ? const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 3),
          child: Text('Tidak ada', style: TextStyle(color: AppColors.muted)),
        ),
      ]
    : [for (final l in items) _Row('${l.code} · ${l.name}', l.amount)];

// Kartu Laba Rugi: pendapatan - beban = laba/rugi bersih (berbasis akrual).
class _IncomeCard extends StatelessWidget {
  const _IncomeCard({required this.statement});
  final IncomeStatement statement;

  @override
  Widget build(BuildContext context) => _Section(
    title: 'Laba Rugi',
    icon: AppIcons.profitLoss,
    color: AppColors.mint,
    children: [
      const _Group('Pendapatan'),
      ..._lines(statement.revenues),
      _Row('Total pendapatan', statement.totalRevenue, emphasize: true),
      const _Group('Beban'),
      ..._lines(statement.expenses),
      _Row('Total beban', statement.totalExpense, emphasize: true),
      const Divider(height: 20),
      _Row(
        statement.netIncome >= 0 ? 'Laba bersih' : 'Rugi bersih',
        statement.netIncome,
        emphasize: true,
      ),
    ],
  );
}

// Kartu Neraca: aset = liabilitas + ekuitas.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.sheet, required this.date});
  final BalanceSheet sheet;
  final DateTime date;

  @override
  Widget build(BuildContext context) => _Section(
    title: 'Neraca per ${formatShortDate(date)}',
    icon: Icons.balance_rounded,
    color: AppColors.purple,
    children: [
      const _Group('Aset'),
      ..._lines(sheet.assets),
      _Row('Total aset', sheet.totalAssets, emphasize: true),
      const _Group('Liabilitas'),
      ..._lines(sheet.liabilities),
      _Row('Total liabilitas', sheet.totalLiabilities, emphasize: true),
      const _Group('Ekuitas'),
      ..._lines(sheet.equity),
      _Row('Laba ditahan', sheet.retainedEarnings),
      _Row('Total ekuitas', sheet.totalEquity, emphasize: true),
      const Divider(height: 20),
      _Row(
        'Total liabilitas + ekuitas',
        sheet.totalLiabilitiesAndEquity,
        emphasize: true,
      ),
      if (!sheet.isBalanced)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
            'Neraca belum seimbang. Periksa akun yang tidak ada di daftar akun.',
            style: TextStyle(color: _danger),
          ),
        ),
    ],
  );
}

// Kartu Arus Kas: kas masuk dan kas keluar yang benar-benar terjadi (terpisah dari laba rugi).
class _CashFlowCard extends StatelessWidget {
  const _CashFlowCard({required this.flow});
  final CashFlowStatement flow;

  @override
  Widget build(BuildContext context) => _Section(
    title: 'Arus Kas',
    icon: AppIcons.cashFlow,
    color: AppColors.sky,
    children: [
      _Row('Saldo kas awal', flow.openingCash),
      const _Group('Kas masuk'),
      ..._lines(flow.inflows),
      _Row('Total kas masuk', flow.totalInflow, emphasize: true),
      const _Group('Kas keluar'),
      ..._lines(flow.outflows),
      _Row('Total kas keluar', flow.totalOutflow, emphasize: true),
      const Divider(height: 20),
      _Row('Arus kas bersih', flow.netCashFlow, emphasize: true),
      _Row('Saldo kas akhir', flow.closingCash, emphasize: true),
    ],
  );
}

// Kartu ringkasan pemasukan/pengeluaran per cost center.
class _CostCenterCard extends StatelessWidget {
  const _CostCenterCard({required this.statement});
  final CostCenterStatement statement;

  @override
  Widget build(BuildContext context) => _Section(
    key: const ValueKey('report-cost-centers'),
    title: 'Per Cost Center',
    icon: AppIcons.costCenter,
    color: AppColors.pink,
    children: [
      if (statement.lines.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 3),
          child: Text(
            'Belum ada pendapatan atau beban pada periode ini.',
            style: TextStyle(color: AppColors.muted),
          ),
        )
      else
        for (final line in statement.lines) ...[
          _Group('${line.name} · ${line.transactionCount} transaksi'),
          _Row('Pendapatan', line.revenue),
          _Row('Beban', line.expense),
          _Row(line.net >= 0 ? 'Laba' : 'Rugi', line.net, emphasize: true),
        ],
      if (statement.lines.length > 1) ...[
        const Divider(height: 20),
        _Row('Total laba/rugi', statement.totalNet, emphasize: true),
      ],
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          'Hanya transaksi pemasukan/pengeluaran. Piutang dan utang belum '
          'memiliki cost center.',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ),
    ],
  );
}

// Warna merah untuk nilai negatif (mis. rugi) dan peringatan.
const _danger = Color(0xFFDC2626);
