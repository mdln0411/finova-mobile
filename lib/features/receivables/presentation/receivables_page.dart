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
import '../../transactions/domain/finance_transaction.dart';
import '../../transactions/domain/transactions_repository.dart';
import '../application/receivables_controller.dart';
import '../../transactions/domain/bill.dart';
import '../domain/receivable.dart';
import '../domain/receivable_status.dart';
import '../domain/receivables_repository.dart';
import 'receivable_detail_page.dart';
import 'receivable_form_page.dart';
import '../../../core/constants/app_icons.dart';

// Halaman daftar piutang (tagihan ke pelanggan).
class ReceivablesPage extends StatefulWidget {
  const ReceivablesPage({
    super.key,
    required this.company,
    required this.userId,
    required this.repository,
    required this.transactionsRepository,
    required this.chartRepository,
  });

  final CompanyContext company;
  final String? userId;
  final ReceivablesRepository repository;
  final TransactionsRepository transactionsRepository;
  final ChartOfAccountsRepository chartRepository;

  @override
  State<ReceivablesPage> createState() => _ReceivablesPageState();
}

// State daftar piutang; data piutang dan pembayarannya diambil dari ReceivablesController.
class _ReceivablesPageState extends State<ReceivablesPage> {
  late final _controller = ReceivablesController(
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

  // Status pelunasan satu piutang (total diterima & sisa) dihitung dari pembayaran yang tercatat.
  BillSettlement _settlement(Receivable receivable) =>
      receivable.settlement(_controller.payments);

  // Buka form tambah/edit piutang.
  Future<void> _openForm([Receivable? existing]) async {
    _controller.clearMessages();
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReceivableFormPage(
          controller: _controller,
          bookkeepingStartDate: widget.company.company.bookkeepingStartDate,
          revenueAccounts: _accounts.accounts
              .where(
                (account) => isCategoryAccount(account, TransactionType.income),
              )
              .toList(),
          existing: existing,
        ),
      ),
    );
  }

  // Buka halaman detail piutang.
  Future<void> _openDetail(Receivable receivable) async {
    _controller.clearMessages();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ReceivableDetailPage(
          receivable: receivable,
          controller: _controller,
          transactionsRepository: widget.transactionsRepository,
          company: widget.company.company,
          accounts: _accounts.accounts,
        ),
      ),
    );
  }

  // Hapus piutang setelah pengguna mengonfirmasi.
  Future<void> _delete(Receivable receivable) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus piutang?'),
        content: Text('${receivable.number} · ${receivable.customerName}'),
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
    if (confirmed == true) await _controller.delete(receivable);
  }

  // Helper membuat satu kelompok daftar (judul + kartu-kartu piutang).
  Widget _section(
    String title,
    List<Receivable> items, {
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
        for (final (i, receivable) in items.indexed) ...[
          FadeSlideIn(
            delay: staggerDelay(i),
            child: _receivableCard(receivable),
          ),
          const SizedBox(height: 12),
        ],
    ],
  );

  // Kartu satu piutang beserta tombol Edit/Hapus.
  Widget _receivableCard(Receivable receivable) {
    final settlement = _settlement(receivable);
    final canEdit = receivable.canModify(widget.userId);
    return BillCard(
      partyName: receivable.customerName,
      number: receivable.number,
      amount: receivable.amount,
      remaining: settlement.remaining,
      dueDate: formatShortDate(receivable.dueDate),
      statusLabel: receivable.statusLabel(settlement),
      icon: AppIcons.receivable,
      color: _accent,
      onTap: () => _openDetail(receivable),
      actions: [
        if (canEdit) ...[
          TextButton.icon(
            onPressed: _controller.busy ? null : () => _openForm(receivable),
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('Edit'),
          ),
          TextButton.icon(
            onPressed: _controller.busy ? null : () => _delete(receivable),
            icon: const Icon(Icons.delete_rounded, size: 18),
            label: const Text('Hapus'),
          ),
        ],
      ],
    );
  }

  // Mengelompokkan piutang: total belum lunas, terlambat, jatuh tempo 7 hari, lalu semua piutang.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_controller, _accounts]),
    builder: (context, _) {
      final today = dateOnly(DateTime.now());
      final soon = today.add(const Duration(days: 7));
      final approvedOutstanding = _controller.receivables.where((receivable) {
        return receivable.isApproved && !_settlement(receivable).isPaid;
      }).toList();
      final dueSoon = approvedOutstanding.where((receivable) {
        final due = dateOnly(receivable.dueDate);
        return !due.isBefore(today) && !due.isAfter(soon);
      }).toList();
      final overdue = approvedOutstanding
          .where((receivable) => dateOnly(receivable.dueDate).isBefore(today))
          .toList();
      final outstanding = approvedOutstanding.fold<int>(
        0,
        (total, receivable) => total + _settlement(receivable).remaining,
      );
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          PageHeader(
            title: 'Piutang',
            subtitle: 'Pantau tagihan customer dan catat pembayaran setelah piutang disetujui.',
            icon: AppIcons.receivable,
            color: _accent,
            trailing: _controller.loading
                ? null
                : CountPill(
                    label: 'Belum tertagih ${formatRupiah(outstanding)}',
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
            label: const Text('Tambah piutang'),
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
              empty: 'Tidak ada piutang.',
              color: AppColors.sky,
            ),
            const SizedBox(height: 20),
            _section(
              'Terlambat',
              overdue,
              empty: 'Tidak ada piutang.',
              color: AppColors.orange,
            ),
            const SizedBox(height: 20),
            if (_controller.receivables.isEmpty) ...[
              BillSectionTitle(
                title: 'Semua piutang',
                count: 0,
                color: _accent,
              ),
              const SizedBox(height: 10),
              const EmptyState(
                message: 'Belum ada piutang.',
                hint: 'Tambahkan tagihan customer pertama kamu.',
              ),
            ] else
              _section(
                'Semua piutang',
                _controller.receivables,
                empty: 'Belum ada piutang.',
              ),
          ],
        ],
      );
    },
  );
}

// Warna aksen modul piutang (ungu).
const _accent = AppColors.purple;
