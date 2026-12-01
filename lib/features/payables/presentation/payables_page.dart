import 'package:flutter/material.dart';

import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/finova_card.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/application/chart_of_accounts_controller.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../company/domain/company.dart';
import '../../transactions/domain/bill.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../../transactions/domain/transactions_repository.dart';
import '../application/payables_controller.dart';
import '../domain/payable.dart';
import '../domain/payable_status.dart';
import '../domain/payables_repository.dart';
import 'payable_detail_page.dart';
import 'payable_form_page.dart';

class PayablesPage extends StatefulWidget {
  const PayablesPage({
    super.key,
    required this.company,
    required this.userId,
    required this.repository,
    required this.transactionsRepository,
    required this.chartRepository,
  });

  final CompanyContext company;
  final String? userId;
  final PayablesRepository repository;
  final TransactionsRepository transactionsRepository;
  final ChartOfAccountsRepository chartRepository;

  @override
  State<PayablesPage> createState() => _PayablesPageState();
}

class _PayablesPageState extends State<PayablesPage> {
  late final _controller = PayablesController(
    widget.repository,
    companyId: widget.company.company.id,
    userId: widget.userId,
    role: widget.company.role,
  );
  late final _accounts = ChartOfAccountsController(
    widget.chartRepository,
    companyId: widget.company.company.id,
    canInitialize: false,
  );

  @override
  void dispose() {
    _controller.dispose();
    _accounts.dispose();
    super.dispose();
  }

  BillSettlement _settlement(Payable payable) =>
      payable.settlement(_controller.payments);

  Future<void> _openForm([Payable? existing]) async {
    _controller.clearMessages();
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PayableFormPage(
          controller: _controller,
          bookkeepingStartDate: widget.company.company.bookkeepingStartDate,
          expenseAccounts: _accounts.accounts
              .where(
                (account) =>
                    isCategoryAccount(account, TransactionType.expense),
              )
              .toList(),
          existing: existing,
        ),
      ),
    );
  }

  Future<void> _openDetail(Payable payable) async {
    _controller.clearMessages();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PayableDetailPage(
          payable: payable,
          controller: _controller,
          transactionsRepository: widget.transactionsRepository,
          company: widget.company.company,
          accounts: _accounts.accounts,
        ),
      ),
    );
  }

  Future<void> _delete(Payable payable) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus utang?'),
        content: Text('${payable.number} · ${payable.supplierName}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _controller.delete(payable);
  }

  Widget _section(String title, List<Payable> items) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      if (items.isEmpty)
        const FinovaCard(child: Text('Tidak ada utang.'))
      else
        for (final payable in items) ...[
          _payableCard(payable),
          const SizedBox(height: 10),
        ],
    ],
  );

  Widget _payableCard(Payable payable) {
    final settlement = _settlement(payable);
    final canEdit = payable.canModify(widget.userId);
    return FinovaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => _openDetail(payable),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        payable.supplierName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatRupiah(payable.amount),
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Nomor ${payable.number}'),
                const SizedBox(height: 8),
                _StatusChip(label: payable.statusLabel(settlement)),
                const SizedBox(height: 8),
                Text('Sisa tagihan: ${formatRupiah(settlement.remaining)}'),
                Text('Jatuh tempo: ${formatShortDate(payable.dueDate)}'),
              ],
            ),
          ),
          if (canEdit) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: _controller.busy ? null : () => _openForm(payable),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                ),
                TextButton.icon(
                  onPressed: _controller.busy ? null : () => _delete(payable),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Hapus'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_controller, _accounts]),
    builder: (context, _) {
      final today = dateOnly(DateTime.now());
      final soon = today.add(const Duration(days: 7));
      final approvedOutstanding = _controller.payables.where((payable) {
        return payable.isApproved && !_settlement(payable).isPaid;
      }).toList();
      final dueSoon = approvedOutstanding.where((payable) {
        final due = dateOnly(payable.dueDate);
        return !due.isBefore(today) && !due.isAfter(soon);
      }).toList();
      final overdue = approvedOutstanding
          .where((payable) => dateOnly(payable.dueDate).isBefore(today))
          .toList();
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Utang',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pantau tagihan pemasok dan catat pembayaran setelah utang disetujui.',
            style: TextStyle(height: 1.5),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed:
                _controller.busy ||
                    _accounts.loading ||
                    _accounts.loadError != null
                ? null
                : () => _openForm(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Tambah utang'),
          ),
          if (_accounts.loadError != null) ...[
            const SizedBox(height: 12),
            AuthMessage(message: _accounts.loadError!),
          ],
          const SizedBox(height: 22),
          if (_controller.actionError != null)
            AuthMessage(message: _controller.actionError!),
          if (_controller.notice != null)
            AuthMessage(message: _controller.notice!, isError: false),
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
          ] else ...[
            _section('Jatuh tempo ≤ 7 hari', dueSoon),
            const SizedBox(height: 16),
            _section('Terlambat', overdue),
            const SizedBox(height: 16),
            Text(
              'Semua utang',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (_controller.payables.isEmpty)
              const FinovaCard(child: Text('Belum ada utang.'))
            else
              for (final payable in _controller.payables) ...[
                _payableCard(payable),
                const SizedBox(height: 10),
              ],
          ],
        ],
      );
    },
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Chip(
    label: Text(label),
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
  );
}
