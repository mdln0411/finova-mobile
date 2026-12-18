import 'dart:async';

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/filter_pills.dart';
import '../../../core/widgets/bill_widgets.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/status_toast.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/application/chart_of_accounts_controller.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../company/domain/company.dart';
import '../../cost_centers/domain/cost_center.dart';
import '../application/transactions_controller.dart';
import '../domain/finance_transaction.dart';
import '../domain/transactions_repository.dart';
import 'transaction_form_page.dart';
import 'widgets/receipt_viewer.dart';
import 'widgets/transaction_tile.dart';
import '../../../core/constants/app_icons.dart';

// Halaman daftar transaksi pemasukan dan pengeluaran.
class TransactionsPage extends StatefulWidget {
  const TransactionsPage({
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
  State<TransactionsPage> createState() => _TransactionsPageState();
}

// State daftar transaksi; data dari TransactionsController dan daftar akun.
class _TransactionsPageState extends State<TransactionsPage> {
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

  // Mulai berlangganan (stream) data cost center.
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

  // Membuka foto struk transaksi.
  void _viewReceipt(FinanceTransaction tx) =>
      showReceiptDialog(context, () => _controller.loadReceipt(tx));

  @override
  void dispose() {
    unawaited(_ccSubscription?.cancel());
    _controller.dispose();
    _accounts.dispose();
    super.dispose();
  }

  // Cari nama akun dari kodenya untuk ditampilkan di kartu transaksi.
  String _accountName(String code) {
    final account = _accounts.accounts.where((a) => a.code == code).firstOrNull;
    return account == null ? code : '${account.code} · ${account.name}';
  }

  // Buka form tambah/edit transaksi, lalu tampilkan toast setelah tersimpan.
  Future<void> _openForm([FinanceTransaction? existing]) async {
    _controller.clearMessages();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TransactionFormPage(
          controller: _controller,
          accounts: _accounts.accounts,
          bookkeepingStartDate: widget.company.company.bookkeepingStartDate,
          costCenters: _costCenters,
          existing: existing,
          companyName: widget.company.company.name,
        ),
      ),
    );
    final notice = _controller.notice;
    if (saved != true || notice == null || !mounted) return;
    // Notifikasi melayang menggantikan banner di atas daftar, yang mudah
    // terlewat karena berada di luar layar setelah form ditutup.
    _controller.clearMessages();
    final offline = notice == TransactionsController.offlineNotice;
    showStatusToast(
      context,
      title: existing != null
          ? 'Transaksi diperbarui'
          : offline
          ? 'Tersimpan di perangkat'
          : 'Transaksi diajukan',
      message: existing != null
          ? 'Perubahan menunggu persetujuan Manager.'
          : notice,
      icon: offline ? Icons.cloud_off_rounded : Icons.send_rounded,
    );
  }

  // Konfirmasi lalu hapus transaksi.
  Future<void> _confirmDelete(FinanceTransaction tx) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus transaksi?'),
        content: Text(tx.description),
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
    if (ok == true) await _controller.delete(tx);
  }

  // Tombol Edit/Hapus hanya untuk pembuat transaksi selama masih bisa diubah (masih pending dan sudah tersinkron ke server).
  Widget? _ownerActions(FinanceTransaction tx) {
    if (!tx.canModify(widget.userId)) return null;
    return Wrap(
      spacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _controller.busy || _accounts.loading
              ? null
              : () => _openForm(tx),
          icon: const Icon(Icons.edit_rounded, size: 18),
          label: const Text('Edit'),
        ),
        TextButton.icon(
          onPressed: _controller.busy ? null : () => _confirmDelete(tx),
          icon: const Icon(Icons.delete_rounded, size: 18),
          label: const Text('Hapus'),
        ),
      ],
    );
  }

  // Tampilan: tombol tambah, lalu loading / error / kosong / daftar transaksi.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_controller, _accounts]),
    builder: (context, _) {
      final controller = _controller;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const PageHeader(
            title: 'Transaksi',
            subtitle: 'Pemasukan dan pengeluaran baru berstatus Menunggu sampai disetujui Manager.',
            icon: AppIcons.transactions,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed:
                controller.busy ||
                    _accounts.loading ||
                    _accounts.loadError != null
                ? null
                : () => _openForm(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Tambah transaksi'),
          ),
          if (_accounts.loadError != null) ...[
            const SizedBox(height: 12),
            AuthMessage(message: _accounts.loadError!),
          ],
          const SizedBox(height: 20),
          FilterPills<TransactionStatus?>(
            key: const ValueKey('tx-status-filter'),
            selected: controller.filter,
            onSelected: controller.setFilter,
            options: [
              const FilterOption(null, 'Semua'),
              for (final status in TransactionStatus.values)
                FilterOption(status, status.label),
            ],
          ),
          const SizedBox(height: 20),
          if (controller.actionError != null)
            AuthMessage(message: controller.actionError!),
          if (controller.notice != null)
            AuthMessage(message: controller.notice!, isError: false),
          if (controller.syncingCount > 0) ...[
            InfoNote(
              key: const Key('tx-syncing-note'),
              icon: Icons.cloud_upload_rounded,
              color: AppColors.orange,
              message:
                  '${controller.syncingCount} transaksi tersimpan di perangkat '
                  'dan akan dikirim otomatis saat ada sinyal.',
            ),
            const SizedBox(height: 12),
          ],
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
          ] else if (controller.visibleTransactions.isEmpty)
            EmptyState(
              message: controller.transactions.isEmpty
                  ? 'Belum ada transaksi.'
                  : 'Tidak ada transaksi dengan status ini.',
              hint: controller.transactions.isEmpty
                  ? 'Yuk catat transaksi pertama Anda!'
                  : 'Coba pilih status lain.',
            )
          else
            for (final (i, tx) in controller.visibleTransactions.indexed) ...[
              FadeSlideIn(
                key: ValueKey(tx.id),
                delay: staggerDelay(i),
                child: TransactionTile(
                  transaction: tx,
                  accountName: _accountName,
                  costCenterName: _costCenterName(tx.costCenterId),
                  onViewReceipt: () => _viewReceipt(tx),
                  footer: _ownerActions(tx),
                ),
              ),
              const SizedBox(height: 12),
            ],
        ],
      );
    },
  );
}
