import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/bill_widgets.dart';
import '../../../core/widgets/finova_card.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../transactions/presentation/widgets/bill_payment_tile.dart';
import '../../transactions/presentation/widgets/receipt_viewer.dart';
import '../../chart_of_accounts/domain/chart_account.dart';
import '../../chart_of_accounts/domain/default_chart_of_accounts.dart';
import '../../company/domain/company.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../../transactions/domain/transactions_repository.dart';
import '../application/payables_controller.dart';
import '../domain/payable.dart';
import '../domain/payable_status.dart';
import '../../../core/constants/app_icons.dart';

// Halaman detail satu utang: info tagihan, riwayat pembayaran, dan tombol aksi.
class PayableDetailPage extends StatelessWidget {
  const PayableDetailPage({
    super.key,
    required this.payable,
    required this.controller,
    required this.transactionsRepository,
    required this.company,
    required this.accounts,
  });

  final Payable payable;
  final PayablesController controller;
  final TransactionsRepository transactionsRepository;
  final Company company;
  final List<ChartAccount> accounts;

  // Cek akun Utang Usaha tersedia; tanpa akun ini utang tidak bisa disetujui.
  bool get _hasPayableAccount => accounts.any(
    (account) =>
        account.code == payableAccountCode &&
        account.type == AccountType.liability &&
        account.isPosting &&
        account.isActive,
  );
  // Cek ada akun kas/bank aktif untuk mencatat pembayaran.
  bool get _hasCashAccount =>
      accounts.any((account) => isCashBankAccount(account) && account.isActive);

  // Manager menolak utang dengan alasan.
  Future<void> _reject(BuildContext context, Payable currentPayable) async {
    final reason = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tolak utang?'),
        content: TextField(
          controller: reason,
          maxLength: TransactionLimits.maxRejectReason,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Alasan penolakan'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, reason.text),
            child: const Text('Tolak'),
          ),
        ],
      ),
    );
    reason.dispose();
    if (result != null) await controller.reject(currentPayable, result);
  }

  // Buka dialog catat pembayaran utang.
  Future<void> _recordPayment(
    BuildContext context,
    Payable currentPayable,
    List<FinanceTransaction> payments,
    int remaining,
  ) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (context) => _RecordPaymentDialog(
        payable: currentPayable,
        remaining: remaining,
        payments: payments,
        company: company,
        accounts: accounts,
        repository: transactionsRepository,
      ),
    );
    if (created == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pembayaran diajukan untuk persetujuan Manager.'),
        ),
      );
    }
  }

  // Tampilan detail: kartu sisa tagihan, rincian, foto nota, tombol setujui/tolak, dan riwayat pembayaran.
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detail utang')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final currentPayable =
              controller.payables
                  .where((item) => item.id == payable.id)
                  .firstOrNull ??
              payable;
          final payments = currentPayable.paymentsFrom(controller.payments);
          final settlement = currentPayable.settlement(payments);
          final remaining = settlement.remaining;
          final paymentStatus = currentPayable.statusLabel(settlement);
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              if (controller.actionError != null)
                AuthMessage(message: controller.actionError!),
              if (controller.notice != null)
                AuthMessage(message: controller.notice!, isError: false),
              FadeSlideIn(
                child: BillHeroCard(
                  partyName: currentPayable.supplierName,
                  number: currentPayable.number,
                  amount: currentPayable.amount,
                  remaining: remaining,
                  statusLabel: paymentStatus,
                  icon: AppIcons.payable,
                  color: AppColors.orange,
                ),
              ),
              const SizedBox(height: 16),
              FadeSlideIn(
                delay: staggerDelay(1),
                child: FinovaCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      DetailLine(
                        'Jumlah utang',
                        formatRupiah(currentPayable.amount),
                        icon: Icons.receipt_long_rounded,
                      ),
                      DetailLine(
                        'Tanggal tagihan',
                        formatShortDate(currentPayable.issueDate),
                        icon: Icons.today_rounded,
                      ),
                      DetailLine(
                        'Jatuh tempo',
                        formatShortDate(currentPayable.dueDate),
                        icon: Icons.event_rounded,
                      ),
                      DetailLine(
                        'Persetujuan',
                        currentPayable.status.label,
                        icon: Icons.verified_rounded,
                      ),
                      if (currentPayable.description.isNotEmpty)
                        DetailLine(
                          'Keterangan',
                          currentPayable.description,
                          icon: Icons.notes_rounded,
                        ),
                      if (currentPayable.rejectReason != null)
                        DetailLine(
                          'Alasan ditolak',
                          currentPayable.rejectReason!,
                          icon: Icons.report_gmailerrorred_rounded,
                        ),
                    ],
                  ),
                ),
              ),
              if (currentPayable.hasReceipt) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const ValueKey('payable-receipt'),
                  onPressed: () => showReceiptDialog(
                    context,
                    () => controller.loadReceipt(currentPayable),
                    title: 'Foto nota utang',
                  ),
                  icon: const Icon(AppIcons.receipt),
                  label: const Text('Lihat foto nota'),
                ),
              ],
              if (controller.isManager && currentPayable.isPending) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: controller.busy
                          ? null
                          : () => controller.approve(currentPayable),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Setujui'),
                    ),
                    OutlinedButton.icon(
                      onPressed: controller.busy
                          ? null
                          : () => _reject(context, currentPayable),
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('Tolak'),
                    ),
                  ],
                ),
              ],
              if (currentPayable.isApproved && !settlement.isPaid) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed:
                      _hasPayableAccount && _hasCashAccount && !controller.busy
                      ? () => _recordPayment(
                          context,
                          currentPayable,
                          payments,
                          remaining,
                        )
                      : null,
                  icon: const Icon(Icons.payments_rounded),
                  label: const Text('Catat pembayaran'),
                ),
                if (!_hasPayableAccount)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: InfoNote(
                      message:
                          'Akun Utang ($payableAccountCode) belum tersedia. Minta Manager menyiapkan kategori akun.',
                      color: AppColors.orange,
                    ),
                  ),
                if (_hasPayableAccount && !_hasCashAccount)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: InfoNote(
                      message: 'Akun Kas/Bank belum tersedia. Minta Manager menyiapkan kategori akun.',
                      color: AppColors.orange,
                    ),
                  ),
              ],
              const SizedBox(height: 28),
              BillSectionTitle(
                title: 'Riwayat pembayaran',
                count: payments.length,
                color: AppColors.orange,
              ),
              const SizedBox(height: 10),
              if (payments.isEmpty)
                const EmptyState(message: 'Belum ada pembayaran.')
              else
                for (final (i, payment) in payments.indexed) ...[
                  FadeSlideIn(
                    delay: staggerDelay(i),
                    child: BillPaymentTile(payment: payment),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          );
        },
      ),
    ),
  );
}

// Dialog mencatat pembayaran utang (nominal + akun kas/bank).
class _RecordPaymentDialog extends StatefulWidget {
  const _RecordPaymentDialog({
    required this.payable,
    required this.remaining,
    required this.payments,
    required this.company,
    required this.accounts,
    required this.repository,
  });

  final Payable payable;
  final int remaining;
  final List<FinanceTransaction> payments;
  final Company company;
  final List<ChartAccount> accounts;
  final TransactionsRepository repository;

  @override
  State<_RecordPaymentDialog> createState() => _RecordPaymentDialogState();
}

class _RecordPaymentDialogState extends State<_RecordPaymentDialog> {
  late final _amount = TextEditingController();
  late final List<ChartAccount> _cashAccounts = widget.accounts
      .where((account) => isCashBankAccount(account) && account.isActive)
      .toList();
  String? _cashAccountId;
  String? _error;
  bool _busy = false;

  // Sisa yang masih bisa dibayar = sisa utang dikurangi pembayaran yang masih pending (mencegah bayar ganda).
  int get _available {
    final available =
        widget.remaining -
        widget.payments
            .where((payment) => payment.isPending)
            .fold<int>(0, (total, payment) => total + payment.amount);
    return available > 0 ? available : 0;
  }

  @override
  void initState() {
    super.initState();
    _cashAccountId = _cashAccounts.firstOrNull?.code;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  // Validasi nominal, lalu buat transaksi pengeluaran pending yang menunggu persetujuan Manager.
  Future<void> _submit() async {
    final amount = int.tryParse(_amount.text) ?? 0;
    if (amount <= 0) {
      setState(() => _error = 'Jumlah harus lebih dari Rp 0.');
      return;
    }
    if (amount > _available) {
      setState(() => _error = 'Pembayaran melebihi sisa yang belum diajukan.');
      return;
    }
    final draft = TransactionDraft(
      type: TransactionType.expense,
      amount: amount,
      date: dateOnly(DateTime.now()),
      description:
          'Pembayaran utang ${widget.payable.number} · ${widget.payable.supplierName}',
      cashAccountId: _cashAccountId ?? '',
      categoryAccountId: payableAccountCode,
      payableId: widget.payable.id,
    );
    final error = draft.validate(
      accounts: widget.accounts,
      bookkeepingStartDate: widget.company.bookkeepingStartDate,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _error = null;
      _busy = true;
    });
    try {
      final id = widget.repository.newTransactionId(widget.company.id);
      await widget.repository.create(widget.company.id, id, draft);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is TransactionFailure
              ? error.message
              : 'Pembayaran belum dapat dicatat. Silakan coba lagi.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Catat pembayaran'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Sisa yang belum diajukan: ${formatRupiah(_available)}'),
          const SizedBox(height: 12),
          if (_error != null) AuthMessage(message: _error!),
          TextField(
            controller: _amount,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(15),
            ],
            decoration: const InputDecoration(labelText: 'Jumlah (Rp)'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue:
                _cashAccounts.any((account) => account.code == _cashAccountId)
                ? _cashAccountId
                : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Akun Kas/Bank'),
            items: [
              for (final account in _cashAccounts)
                DropdownMenuItem(
                  value: account.code,
                  child: Text('${account.code} · ${account.name}'),
                ),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() => _cashAccountId = value),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _busy || _available <= 0 ? null : _submit,
        child: Text(_busy ? 'Menyimpan…' : 'Ajukan pembayaran'),
      ),
    ],
  );
}
