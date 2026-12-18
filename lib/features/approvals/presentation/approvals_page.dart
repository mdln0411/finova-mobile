import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/status_toast.dart';
import '../../../core/widgets/page_header.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/application/chart_of_accounts_controller.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../company/domain/company.dart';
import '../../cost_centers/domain/cost_center.dart';
import '../../transactions/application/transactions_controller.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../../transactions/domain/transactions_repository.dart';
import '../../transactions/presentation/widgets/receipt_viewer.dart';
import '../../transactions/presentation/widgets/transaction_tile.dart';

/// Daftar transaksi `pending`. Tombol keputusan hanya untuk Manager;
/// Rules tetap menolak keputusan dari Finance.
class ApprovalsPage extends StatefulWidget {
  const ApprovalsPage({
    super.key,
    required this.company,
    required this.userId,
    required this.repository,
    required this.chartRepository,
    this.costCentersRepository,
  });
  final CompanyContext company;
  final String? userId;
  final TransactionsRepository repository;
  final ChartOfAccountsRepository chartRepository;
  final CostCentersRepository? costCentersRepository;
  @override
  State<ApprovalsPage> createState() => _ApprovalsPageState();
}

// State halaman persetujuan; memuat transaksi pending dan daftar cost center.
class _ApprovalsPageState extends State<ApprovalsPage> {
  late final _controller = TransactionsController(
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

  List<CostCenter> _costCenters = const [];
  StreamSubscription<List<CostCenter>>? _ccSubscription;

  // Mulai berlangganan (stream) data cost center dari database.
  @override
  void initState() {
    super.initState();
    final repo = widget.costCentersRepository;
    // Cost center opsional: gagal dimuat cukup membuat pilihan kosong.
    _ccSubscription = repo?.watchCostCenters(widget.company.company.id).listen((
      items,
    ) {
      if (mounted) setState(() => _costCenters = items);
    }, onError: (Object _) {});
  }

  String? _costCenterName(String? id) => id == null
      ? null
      : _costCenters.where((c) => c.id == id).firstOrNull?.name;

  // Membuka foto struk/nota transaksi.
  void _viewReceipt(FinanceTransaction tx) =>
      showReceiptDialog(context, () => _controller.loadReceipt(tx));

  @override
  void dispose() {
    unawaited(_ccSubscription?.cancel());
    _controller.dispose();
    _accounts.dispose();
    super.dispose();
  }

  String _accountName(String code) {
    final account = _accounts.accounts.where((a) => a.code == code).firstOrNull;
    return account == null ? code : '${account.code} · ${account.name}';
  }

  // Tolak: minta alasan lewat dialog, lalu kirim penolakan ke controller.
  Future<void> _reject(FinanceTransaction tx) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectDialog(),
    );
    if (reason == null) return;
    final ok = await _controller.reject(tx, reason);
    if (ok && mounted) {
      showStatusToast(
        context,
        success: false,
        title: 'Transaksi ditolak',
        message: '${_summary(tx)} dikembalikan ke pembuatnya.',
      );
    }
  }

  // Setujui transaksi; tampilkan toast sukses atau pesan error.
  Future<void> _approve(FinanceTransaction tx) async {
    final ok = await _controller.approve(tx);
    if (!mounted) return;
    if (ok) {
      showStatusToast(
        context,
        title: 'Transaksi disetujui',
        message: '${_summary(tx)} sudah masuk saldo dan laporan.',
      );
    } else if (_controller.actionError != null) {
      showStatusToast(
        context,
        success: false,
        icon: Icons.account_balance_wallet_rounded,
        title: 'Belum dapat disetujui',
        message: _controller.actionError!,
      );
    }
  }

  // Ringkasan transaksi untuk pesan toast, mis. "Beli ATK" (-Rp50.000).
  String _summary(FinanceTransaction tx) {
    final sign = tx.type == TransactionType.income ? '+' : '-';
    return '"${tx.description}" ($sign${formatRupiah(tx.amount)})';
  }

  // Daftar transaksi pending: loading -> error -> kosong -> kartu transaksi dengan tombol Setujui/Tolak (khusus Manager).
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_controller, _accounts]),
    builder: (context, _) {
      final controller = _controller;
      final pending = controller.pendingTransactions;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          PageHeader(
            title: 'Persetujuan',
            subtitle: controller.isManager
                ? 'Transaksi yang disetujui atau ditolak tidak dapat diubah lagi.'
                : 'Hanya Manager yang dapat menyetujui atau menolak transaksi.',
            icon: Icons.fact_check_rounded,
            color: AppColors.purple,
          ),
          const SizedBox(height: 20),
          if (controller.actionError != null)
            AuthMessage(message: controller.actionError!),
          if (controller.loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (controller.loadError != null) ...[
            AuthMessage(message: controller.loadError!),
            OutlinedButton.icon(
              onPressed: controller.retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ] else if (pending.isEmpty)
            const EmptyState(
              message: 'Tidak ada transaksi yang menunggu persetujuan.',
              hint: 'Semua beres, Novi ikut senang!',
            )
          else ...[
            Align(
              alignment: Alignment.centerLeft,
              child: CountPill(
                label: '${pending.length} transaksi menunggu',
                color: AppColors.purple,
              ),
            ),
            const SizedBox(height: 12),
            for (final (i, tx) in pending.indexed) ...[
              FadeSlideIn(
                key: ValueKey(tx.id),
                delay: staggerDelay(i),
                child: TransactionTile(
                  transaction: tx,
                  accountName: _accountName,
                  costCenterName: _costCenterName(tx.costCenterId),
                  onViewReceipt: () => _viewReceipt(tx),
                  footer: controller.isManager
                      ? Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: controller.busy
                                  ? null
                                  : () => _approve(tx),
                              icon: const Icon(Icons.check_rounded, size: 18),
                              label: const Text('Setujui'),
                            ),
                            OutlinedButton.icon(
                              onPressed: controller.busy
                                  ? null
                                  : () => _reject(tx),
                              icon: const Icon(Icons.close_rounded, size: 18),
                              label: const Text('Tolak'),
                            ),
                          ],
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ],
      );
    },
  );
}

// Dialog isian alasan penolakan (wajib diisi).
class _RejectDialog extends StatefulWidget {
  const _RejectDialog();
  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final error = validateRejectReason(_reason.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, _reason.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tolak transaksi'),
    content: TextField(
      controller: _reason,
      autofocus: true,
      maxLines: 3,
      maxLength: TransactionLimits.maxRejectReason,
      decoration: InputDecoration(
        labelText: 'Alasan penolakan',
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Tolak')),
    ],
  );
}
