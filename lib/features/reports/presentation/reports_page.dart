import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/finova_card.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../company/domain/company.dart';
import '../../ledger/domain/ledger_repository.dart';
import '../../payables/domain/payables_repository.dart';
import '../../receivables/domain/receivables_repository.dart';
import '../application/reports_controller.dart';
import '../data/report_pdf.dart';
import '../domain/financial_report.dart';

/// Laporan keuangan sederhana: laba rugi, neraca, arus kas, dan export PDF.
class ReportsPage extends StatefulWidget {
  const ReportsPage({
    super.key,
    required this.company,
    required this.ledgerRepository,
    required this.chartRepository,
    required this.receivablesRepository,
    required this.payablesRepository,
  });
  final CompanyContext company;
  final LedgerRepository ledgerRepository;
  final ChartOfAccountsRepository chartRepository;
  final ReceivablesRepository receivablesRepository;
  final PayablesRepository payablesRepository;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late final _controller = ReportsController(
    ledgerRepository: widget.ledgerRepository,
    chartRepository: widget.chartRepository,
    receivablesRepository: widget.receivablesRepository,
    payablesRepository: widget.payablesRepository,
    companyId: widget.company.company.id,
  );
  bool _exporting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final report = _controller.report;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Laporan',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            'Laba rugi, neraca, dan arus kas dari data yang sudah disetujui.',
            style: TextStyle(color: AppColors.muted, height: 1.5),
          ),
          const SizedBox(height: 20),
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
                    : const Icon(Icons.picture_as_pdf_outlined, size: 18),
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
            _IncomeCard(statement: report.incomeStatement),
            const SizedBox(height: 16),
            _BalanceCard(sheet: report.balanceSheet, date: report.to),
            const SizedBox(height: 16),
            _CashFlowCard(flow: report.cashFlow),
          ],
        ],
      );
    },
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FinovaCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        ...children,
      ],
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 2),
    child: Text(
      label,
      style: const TextStyle(
        color: AppColors.muted,
        fontWeight: FontWeight.w700,
        fontSize: 13,
      ),
    ),
  );
}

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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: 12),
          Text(formatRupiah(amount), style: style),
        ],
      ),
    );
  }
}

List<Widget> _lines(List<ReportLine> items) => items.isEmpty
    ? const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 3),
          child: Text('Tidak ada', style: TextStyle(color: AppColors.muted)),
        ),
      ]
    : [for (final l in items) _Row('${l.code} · ${l.name}', l.amount)];

class _IncomeCard extends StatelessWidget {
  const _IncomeCard({required this.statement});
  final IncomeStatement statement;

  @override
  Widget build(BuildContext context) => _Section(
    title: 'Laba Rugi',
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

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.sheet, required this.date});
  final BalanceSheet sheet;
  final DateTime date;

  @override
  Widget build(BuildContext context) => _Section(
    title: 'Neraca per ${formatShortDate(date)}',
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

class _CashFlowCard extends StatelessWidget {
  const _CashFlowCard({required this.flow});
  final CashFlowStatement flow;

  @override
  Widget build(BuildContext context) => _Section(
    title: 'Arus Kas',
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

const _danger = Color(0xFFDC2626);
