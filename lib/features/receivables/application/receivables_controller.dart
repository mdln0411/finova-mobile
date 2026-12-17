import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../company/domain/company.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../../transactions/domain/transaction_receipt.dart';
import '../domain/receivable.dart';
import '../domain/receivable_status.dart';
import '../domain/receivables_repository.dart';

class ReceivablesController extends ChangeNotifier {
  ReceivablesController(
    this.repository, {
    required this.companyId,
    required this.userId,
    required this.role,
  }) {
    retry();
  }

  final ReceivablesRepository repository;
  final String companyId;
  final String? userId;
  final CompanyRole role;
  StreamSubscription<List<Receivable>>? _subscription;
  StreamSubscription<List<FinanceTransaction>>? _paymentSubscription;
  Timer? _timer;
  int _generation = 0;
  bool _disposed = false;
  bool _receivablesLoaded = false;
  bool _paymentsLoaded = false;
  String? _receivablesError;
  String? _paymentsError;
  bool loading = true;
  bool busy = false;
  List<Receivable> receivables = const [];
  List<FinanceTransaction> payments = const [];
  String? loadError;
  String? actionError;
  String? notice;

  bool get isManager => role == CompanyRole.manager;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  String newReceivableId() => repository.newReceivableId(companyId);

  void retry() {
    if (_disposed || busy) return;
    final generation = ++_generation;
    unawaited(_subscription?.cancel());
    unawaited(_paymentSubscription?.cancel());
    _timer?.cancel();
    receivables = const [];
    payments = const [];
    _receivablesLoaded = false;
    _paymentsLoaded = false;
    _receivablesError = null;
    _paymentsError = null;
    loading = true;
    loadError = null;
    _emit();
    _timer = Timer(const Duration(seconds: 25), () {
      if (_disposed || generation != _generation || !loading) return;
      loading = false;
      loadError =
          'Server belum merespons. Periksa koneksi lalu muat ulang piutang.';
      _emit();
    });
    _subscription = repository
        .watchReceivables(companyId)
        .listen(
          (value) {
            if (_disposed || generation != _generation) return;
            receivables = value;
            _receivablesLoaded = true;
            _receivablesError = null;
            _updateLoadState();
            _emit();
          },
          onError: (Object error) {
            if (_disposed || generation != _generation) return;
            receivables = const [];
            _receivablesLoaded = true;
            _receivablesError = _message(error);
            _updateLoadState();
            _emit();
          },
        );
    _paymentSubscription = repository
        .watchPayments(companyId)
        .listen(
          (value) {
            if (_disposed || generation != _generation) return;
            payments = value;
            _paymentsLoaded = true;
            _paymentsError = null;
            _updateLoadState();
            _emit();
          },
          onError: (Object error) {
            if (_disposed || generation != _generation) return;
            payments = const [];
            _paymentsLoaded = true;
            _paymentsError = _message(error);
            _updateLoadState();
            _emit();
          },
        );
  }

  void _updateLoadState() {
    loading = !_receivablesLoaded || !_paymentsLoaded;
    if (!loading) {
      _timer?.cancel();
      loadError = _receivablesError ?? _paymentsError;
    }
  }

  String _message(Object error) => error is ReceivableFailure
      ? error.message
      : 'Piutang belum dapat diakses. Silakan coba lagi.';

  void clearMessages() {
    actionError = null;
    notice = null;
    _emit();
  }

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

  Future<bool> create(Receivable receivable, {ReceiptImage? receipt}) => _run(
    () => repository.create(companyId, receivable, receipt: receipt),
    'Piutang diajukan dan menunggu persetujuan Manager.',
  );

  Future<bool> update(
    Receivable existing,
    Receivable receivable, {
    ReceiptImage? receipt,
    bool removeReceipt = false,
  }) {
    if (!existing.canModify(userId) || existing.id != receivable.id) {
      return _denied();
    }
    return _run(
      () => repository.update(
        companyId,
        receivable,
        receipt: receipt,
        removeReceipt: removeReceipt && existing.hasReceipt,
      ),
      'Piutang diperbarui.',
    );
  }

  Future<bool> delete(Receivable receivable) {
    if (!receivable.canModify(userId)) return _denied();
    return _run(
      () => repository.delete(
        companyId,
        receivable.id,
        hasReceipt: receivable.hasReceipt,
      ),
      'Piutang dihapus.',
    );
  }

  /// Foto nota piutang; galat dibiarkan naik agar UI dapat menampilkannya.
  Future<ReceiptImage?> loadReceipt(Receivable receivable) async {
    if (!receivable.hasReceipt) return null;
    try {
      return await repository.fetchReceipt(companyId, receivable.id);
    } catch (error) {
      throw ReceivableFailure(_message(error));
    }
  }

  Future<bool> approve(Receivable receivable) {
    if (!isManager || !receivable.isPending) return _denied();
    return _run(
      () => repository.approve(companyId, receivable.id),
      'Piutang disetujui.',
    );
  }

  Future<bool> reject(Receivable receivable, String reason) {
    if (!isManager || !receivable.isPending) return _denied();
    final error = validateRejectReason(reason);
    if (error != null) {
      actionError = error;
      _emit();
      return Future.value(false);
    }
    return _run(
      () => repository.reject(companyId, receivable.id, reason.trim()),
      'Piutang ditolak.',
    );
  }

  Future<bool> _denied() {
    actionError = 'Aksi tidak diizinkan untuk piutang ini.';
    _emit();
    return Future.value(false);
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _timer?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_paymentSubscription?.cancel());
    super.dispose();
  }
}
