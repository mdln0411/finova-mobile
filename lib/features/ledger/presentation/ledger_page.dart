import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/finova_card.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/application/chart_of_accounts_controller.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../company/domain/company.dart';
import '../../payables/domain/payables_repository.dart';
import '../../receivables/domain/receivables_repository.dart';
import '../application/ledger_controller.dart';
import '../domain/ledger_calculator.dart';
import '../domain/ledger_repository.dart';
import '../../../core/widgets/squircle_icon_badge.dart';

/// Buku besar per akun, dihitung dari transaksi yang sudah disetujui.
class LedgerPage extends StatefulWidget {
  const LedgerPage({
    super.key,
    required this.company,
    required this.repository,
    required this.chartRepository,
    this.receivablesRepository,
    this.payablesRepository,
  });
  final CompanyContext company;
  final LedgerRepository repository;
  final ChartOfAccountsRepository chartRepository;
  final ReceivablesRepository? receivablesRepository;
  final PayablesRepository? payablesRepository;
  @override
  State<LedgerPage> createState() => _LedgerPageState();
}

// State buku besar: memilih akun dan rentang tanggal, lalu menampilkan mutasi akun tersebut.
class _LedgerPageState extends State<LedgerPage> {
  late final _ledger = LedgerController(
    widget.repository,
    companyId: widget.company.company.id,
    receivablesRepository: widget.receivablesRepository,
    payablesRepository: widget.payablesRepository,
  );
  late final _accounts = ChartOfAccountsController(
    widget.chartRepository,
    companyId: widget.company.company.id,
    canInitialize: false,
  );

  @override
  void dispose() {
    _ledger.dispose();
    _accounts.dispose();
    super.dispose();
  }

  // Pilih rentang tanggal untuk menyaring mutasi ledger.
  Future<void> _pickRange() async {
    final now = DateTime.now();
    final start = widget.company.company.bookkeepingStartDate;
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(now.year, now.month, now.day);
    final current = _ledger.from != null && _ledger.to != null
        ? DateTimeRange(
            start: DateTime(
              _ledger.from!.year,
              _ledger.from!.month,
              _ledger.from!.day,
            ),
            end: DateTime(_ledger.to!.year, _ledger.to!.month, _ledger.to!.day),
          )
        : null;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first.isAfter(last) ? last : first,
      lastDate: last,
      initialDateRange: current,
      helpText: 'Pilih rentang tanggal',
    );
    if (picked != null) _ledger.setRange(picked.start, picked.end);
  }

  // Tampilan: pilihan akun, filter tanggal, ringkasan debit/kredit/saldo, lalu daftar mutasi.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_ledger, _accounts]),
    builder: (context, _) {
      final postingAccounts =
          _accounts.accounts.where((a) => a.isPosting).toList()
            ..sort((a, b) => a.code.compareTo(b.code));
      final ledger = _ledger.ledgerFor(postingAccounts);
      final hasRange = _ledger.from != null && _ledger.to != null;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const PageHeader(
            title: 'Buku Besar',
            subtitle:
                'Mutasi per akun dari transaksi, piutang, dan utang yang sudah '
                'disetujui Manager.',
            icon: Icons.menu_book_rounded,
            color: AppColors.sky,
          ),
          const SizedBox(height: 20),
          if (_accounts.loadError != null) ...[
            AuthMessage(message: _accounts.loadError!),
            OutlinedButton.icon(
              onPressed: _accounts.retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Muat ulang akun'),
            ),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<String>(
            key: const ValueKey('ledger-account'),
            initialValue: ledger?.account.code,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Akun'),
            items: [
              for (final account in postingAccounts)
                DropdownMenuItem(
                  value: account.code,
                  child: Text(
                    '${account.code} · ${account.name}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _accounts.loading ? null : _ledger.selectAccount,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _pickRange,
                icon: const Icon(Icons.date_range_rounded, size: 18),
                label: Text(
                  hasRange
                      ? '${formatShortDate(_ledger.from!)} – ${formatShortDate(_ledger.to!)}'
                      : 'Semua tanggal',
                ),
              ),
              if (hasRange)
                TextButton(
                  onPressed: () => _ledger.setRange(null, null),
                  child: const Text('Hapus filter'),
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (_ledger.loading || _accounts.loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_ledger.loadError != null) ...[
            AuthMessage(message: _ledger.loadError!),
            OutlinedButton.icon(
              onPressed: _ledger.retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ] else if (postingAccounts.isEmpty)
            const EmptyState(
              message:
                  'Kategori akun belum tersedia. Minta Manager menyiapkannya.',
            )
          else if (ledger == null)
            const EmptyState(message: 'Pilih akun untuk melihat buku besar.')
          else ...[
            FadeSlideIn(
              child: _LedgerSummary(
                ledger: ledger,
                showOpening: _ledger.from != null,
              ),
            ),
            const SizedBox(height: 16),
            if (ledger.entries.isEmpty)
              const EmptyState(
                message: 'Belum ada mutasi pada akun dan periode ini.',
              )
            else
              for (final (i, entry) in ledger.entries.indexed) ...[
                FadeSlideIn(
                  delay: staggerDelay(i + 1),
                  child: _LedgerEntryTile(entry: entry),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ],
      );
    },
  );
}

// Kartu ringkasan: saldo awal, total debit, total kredit, dan saldo akhir akun.
class _LedgerSummary extends StatelessWidget {
  const _LedgerSummary({required this.ledger, required this.showOpening});
  final AccountLedger ledger;
  final bool showOpening;

  @override
  Widget build(BuildContext context) => FinovaCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const SquircleIconBadge(
              icon: Icons.menu_book_rounded,
              bgColor: AppColors.sky,
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${ledger.account.code} · ${ledger.account.name}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Saldo normal ${ledger.account.normalBalance.label}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (showOpening)
          _AmountRow(label: 'Saldo awal', amount: ledger.openingBalance),
        _AmountRow(label: 'Total debit', amount: ledger.totalDebit),
        _AmountRow(label: 'Total kredit', amount: ledger.totalCredit),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.soft(AppColors.sky, .14),
            borderRadius: BorderRadius.circular(16),
          ),
          child: _AmountRow(
            label: 'Saldo akhir',
            amount: ledger.closingBalance,
            emphasize: true,
          ),
        ),
      ],
    ),
  );
}

// Satu baris label + nominal di kartu ringkasan.
class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.amount,
    this.emphasize = false,
  });
  final String label;
  final int amount;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: emphasize ? FontWeight.w800 : FontWeight.w500,
      fontSize: emphasize ? 16 : 14,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        children: [
          Text(label, style: style),
          Text(formatRupiah(amount), style: style),
        ],
      ),
    );
  }
}

// Baris satu mutasi ledger: tanggal, keterangan, nominal debit/kredit, dan saldo berjalan.
class _LedgerEntryTile extends StatelessWidget {
  const _LedgerEntryTile({required this.entry});
  final LedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final isDebit = entry.debit > 0;
    return FinovaCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SquircleIconBadge(
            icon: isDebit ? Icons.add_rounded : Icons.remove_rounded,
            bgColor: isDebit ? AppColors.mint : AppColors.orange,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatShortDate(entry.date),
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  entry.description,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${isDebit ? 'Debit' : 'Kredit'} '
                      '${formatRupiah(isDebit ? entry.debit : entry.credit)}',
                      style: TextStyle(
                        color: isDebit ? AppColors.mint : AppColors.orange,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Saldo ${formatRupiah(entry.balance)}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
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
