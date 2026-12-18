import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../company/domain/company.dart';
import '../domain/cash_balance.dart';
import '../domain/finance_transaction.dart';
import '../domain/transaction_receipt.dart';
import '../domain/transactions_repository.dart';

/// Daftar transaksi perusahaan + aksi pembuat dan Manager.
/// Pemeriksaan peran di sini hanya untuk UX; Rules adalah pengaman utama.
class TransactionsController extends ChangeNotifier {
  TransactionsController(
    this.repository, {
    required this.companyId,
    required this.userId,
    required this.role,
  }) {
    retry();
  }
  final TransactionsRepository repository;
  final String companyId;
  final String? userId;
  final CompanyRole role;
  StreamSubscription<List<FinanceTransaction>>? _subscription;
  Timer? _timer;
  int _generation = 0;
  bool _disposed = false;
  bool loading = true;
  bool busy = false;
  List<FinanceTransaction> transactions = const [];
  TransactionStatus? filter;
  String? loadError;
  String? actionError;
  String? notice;

  bool get isManager => role == CompanyRole.manager;

  List<FinanceTransaction> get visibleTransactions => transactions
      .where((tx) => filter == null || tx.status == filter)
      .toList();

  List<FinanceTransaction> get pendingTransactions =>
      transactions.where((tx) => tx.isPending).toList();

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void setFilter(TransactionStatus? value) {
    filter = value;
    _emit();
  }

  void clearMessages() {
    actionError = null;
    notice = null;
    _emit();
  }

  void retry() {
    if (_disposed || busy) return;
    final generation = ++_generation;
    unawaited(_subscription?.cancel());
    _timer?.cancel();
    transactions = const [];
    loading = true;
    loadError = null;
    _emit();
    _timer = Timer(const Duration(seconds: 25), () {
      if (_disposed || generation != _generation || !loading) return;
      loading = false;
      loadError =
          'Server belum merespons. Periksa koneksi lalu muat ulang transaksi.';
      _emit();
    });
    _subscription = repository
        .watchTransactions(companyId)
        .listen(
          (value) {
            if (_disposed || generation != _generation) return;
            _timer?.cancel();
            transactions = value;
            loading = false;
            loadError = null;
            _emit();
          },
          onError: (Object error) {
            if (_disposed || generation != _generation) return;
            _timer?.cancel();
            transactions = const [];
            loading = false;
            loadError = _message(error);
            _emit();
          },
        );
  }

  String _message(Object error) => error is TransactionFailure
      ? error.message
      : 'Transaksi belum dapat diakses. Silakan coba lagi.';

  String newTransactionId() => repository.newTransactionId(companyId);

  Future<bool> _run(Future<void> Function() action, String success) async {
    if (_disposed || busy) return false;
    busy = true;
    actionError = null;
    notice = null;
    _emit();
    try {
      await action();
      if (!_disposed) notice = success;
      return true;
    } catch (error) {
      if (!_disposed) actionError = _message(error);
      return false;
    } finally {
      busy = false;
      _emit();
    }
  }

  Future<bool> create(
    String id,
    TransactionDraft draft, {
    ReceiptImage? receipt,
  }) async {
    final shortfall = _cashShortfall(draft, id: id);
    if (shortfall != null) return _fail(shortfall);
    var synced = true;
    final ok = await _run(
      () async => synced = await repository.create(
        companyId,
        id,
        draft,
        receipt: receipt,
      ),
      'Transaksi diajukan dan menunggu persetujuan Manager.',
    );
    if (ok && !synced && !_disposed) {
      notice = offlineNotice;
      _emit();
    }
    return ok;
  }

  static const offlineNotice =
      'Tersimpan di perangkat. Transaksi dikirim otomatis saat ada sinyal.';

  /// Transaksi yang masih antre di perangkat (belum diterima server).
  int get syncingCount => transactions.where((tx) => tx.isSyncing).length;

  Future<bool> update(
    FinanceTransaction tx,
    TransactionDraft draft, {
    ReceiptImage? receipt,
    bool removeReceipt = false,
  }) {
    if (!tx.canModify(userId)) return _denied();
    final shortfall = _cashShortfall(draft, id: tx.id, createdAt: tx.createdAt);
    if (shortfall != null) return _fail(shortfall);
    return _run(
      () => repository.update(
        companyId,
        tx.id,
        draft,
        receipt: receipt,
        removeReceipt: removeReceipt && tx.hasReceipt,
      ),
      'Transaksi diperbarui.',
    );
  }

  Future<bool> delete(FinanceTransaction tx) {
    if (!tx.canModify(userId)) return _denied();
    return _run(
      () => repository.delete(companyId, tx.id, hasReceipt: tx.hasReceipt),
      'Transaksi dihapus.',
    );
  }

  /// Foto bukti transaksi; galat dibiarkan naik agar UI dapat menampilkannya.
  Future<ReceiptImage?> loadReceipt(FinanceTransaction tx) async {
    if (!tx.hasReceipt) return null;
    try {
      return await repository.fetchReceipt(companyId, tx.id);
    } catch (error) {
      throw TransactionFailure(_message(error));
    }
  }

  Future<bool> approve(FinanceTransaction tx) {
    if (!isManager || !tx.isPending) return _denied();
    // Saldo Kas/Bank tidak boleh minus setelah pengeluaran disetujui.
    final shortfall = CashBalance.shortfallOf(tx, transactions);
    if (shortfall != null) return _fail(shortfall);
    return _run(
      () => repository.approve(companyId, tx.id),
      'Transaksi disetujui.',
    );
  }

  Future<bool> reject(FinanceTransaction tx, String reason) {
    if (!isManager || !tx.isPending) return _denied();
    final error = validateRejectReason(reason);
    if (error != null) {
      actionError = error;
      _emit();
      return Future.value(false);
    }
    return _run(
      () => repository.reject(companyId, tx.id, reason.trim()),
      'Transaksi ditolak.',
    );
  }

  Future<bool> _denied() => _fail('Aksi tidak diizinkan untuk transaksi ini.');

  Future<bool> _fail(String message) {
    actionError = message;
    notice = null;
    _emit();
    return Future.value(false);
  }

  /// Peringatan dini saat pengajuan; pemeriksaan penentu ada di [approve].
  String? _cashShortfall(
    TransactionDraft draft, {
    required String id,
    DateTime? createdAt,
  }) => loading || loadError != null
      // Tanpa data saldo, jangan memblokir; persetujuan tetap memeriksa.
      ? null
      : CashBalance.shortfall(
          transactions,
          type: draft.type,
          amount: draft.amount,
          cashAccountId: draft.cashAccountId,
          date: draft.date,
          createdAt: createdAt ?? DateTime.now(),
          id: id,
        );

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
