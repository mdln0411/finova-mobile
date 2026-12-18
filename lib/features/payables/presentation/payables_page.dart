import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/bill_widgets.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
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
import '../../../core/constants/app_icons.dart';

// Halaman daftar utang (tagihan dari pemasok).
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

// State daftar utang; data utang dan pembayarannya diambil dari PayablesController.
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

  // Status pelunasan satu utang (total terbayar & sisa) dihitung dari pembayaran yang tercatat.
  BillSettlement _settlement(Payable payable) =>
      payable.settlement(_controller.payments);

  // Buka form tambah/edit utang.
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

  // Buka halaman detail utang.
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

  // Hapus utang setelah pengguna mengonfirmasi.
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

  // Helper membuat satu kelompok daftar (judul + kartu-kartu utang).
  Widget _section(
    String title,
    List<Payable> items, {
    required String empty,
    Color color = _accent,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BillSectionTitle(title: title, count: items.length, color: color),
      const SizedBox(height: 10),
      if (items.isEmpty)
        BillEmptyLine(message: empty)
      else
        for (final (i, payable) in items.indexed) ...[
          FadeSlideIn(delay: staggerDelay(i), child: _payableCard(payable)),
          const SizedBox(height: 12),
        ],
    ],
  );

  // Kartu satu utang beserta tombol Edit/Hapus.
  Widget _payableCard(Payable payable) {
    final settlement = _settlement(payable);
    final canEdit = payable.canModify(widget.userId);
    return BillCard(
      partyName: payable.supplierName,
      number: payable.number,
      amount: payable.amount,
      remaining: settlement.remaining,
      dueDate: formatShortDate(payable.dueDate),
      statusLabel: payable.statusLabel(settlement),
      icon: AppIcons.payable,
      color: _accent,
      onTap: () => _openDetail(payable),
      actions: [
        if (canEdit) ...[
          TextButton.icon(
            onPressed: _controller.busy ? null : () => _openForm(payable),
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('Edit'),
          ),
          TextButton.icon(
            onPressed: _controller.busy ? null : () => _delete(payable),
            icon: const Icon(Icons.delete_rounded, size: 18),
            label: const Text('Hapus'),
          ),
        ],
      ],
    );
  }

  // Mengelompokkan utang: total belum lunas, terlambat, jatuh tempo 7 hari, lalu semua utang.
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
      final outstanding = approvedOutstanding.fold<int>(
        0,
        (total, payable) => total + _settlement(payable).remaining,
      );
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          PageHeader(
            title: 'Utang',
            subtitle: 'Pantau tagihan pemasok dan catat pembayaran setelah utang disetujui.',
            icon: AppIcons.payable,
            color: _accent,
            trailing: _controller.loading
                ? null
                : CountPill(
                    label: 'Belum dibayar ${formatRupiah(outstanding)}',
                    color: _accent,
                  ),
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
            _section(
              'Jatuh tempo ≤ 7 hari',
              dueSoon,
              empty: 'Tidak ada utang.',
              color: AppColors.sky,
            ),
            const SizedBox(height: 20),
            _section(
              'Terlambat',
              overdue,
              empty: 'Tidak ada utang.',
              color: AppColors.pink,
            ),
            const SizedBox(height: 20),
            if (_controller.payables.isEmpty) ...[
              BillSectionTitle(title: 'Semua utang', count: 0, color: _accent),
              const SizedBox(height: 10),
              const EmptyState(
                message: 'Belum ada utang.',
                hint: 'Catat tagihan pemasok saat pertama kali diterima.',
              ),
            ] else
              _section(
                'Semua utang',
                _controller.payables,
                empty: 'Belum ada utang.',
              ),
          ],
        ],
      );
    },
  );
}

// Warna aksen modul utang (oranye).
const _accent = AppColors.orange;
