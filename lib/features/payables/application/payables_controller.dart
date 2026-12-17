import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../company/domain/company.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../../transactions/domain/transaction_receipt.dart';
import '../domain/payable.dart';
import '../domain/payable_status.dart';
import '../domain/payables_repository.dart';

class PayablesController extends ChangeNotifier {
  PayablesController(
    this.repository, {
    required this.companyId,
    required this.userId,
    required this.role,
  }) {
    retry();
  }

  final PayablesRepository repository;
  final String companyId;
  final String? userId;
  final CompanyRole role;
  StreamSubscription<List<Payable>>? _subscription;
  StreamSubscription<List<FinanceTransaction>>? _paymentSubscription;
  Timer? _timer;
  int _generation = 0;
  bool _disposed = false;
  bool _payablesLoaded = false;
  bool _paymentsLoaded = false;
  String? _payablesError;
  String? _paymentsError;
  bool loading = true;
  bool busy = false;
  List<Payable> payables = const [];
  List<FinanceTransaction> payments = const [];
  String? loadError;
  String? actionError;
  String? notice;

  bool get isManager => role == CompanyRole.manager;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  String newPayableId() => repository.newPayableId(companyId);

  void retry() {
    if (_disposed || busy) return;
    final generation = ++_generation;
    unawaited(_subscription?.cancel());
    unawaited(_paymentSubscription?.cancel());
    _timer?.cancel();
    payables = const [];
    payments = const [];
    _payablesLoaded = false;
    _paymentsLoaded = false;
    _payablesError = null;
    _paymentsError = null;
    loading = true;
    loadError = null;
    _emit();
    _timer = Timer(const Duration(seconds: 25), () {
      if (_disposed || generation != _generation || !loading) return;
      loading = false;
      loadError =
          'Server belum merespons. Periksa koneksi lalu muat ulang utang.';
      _emit();
    });
    _subscription = repository
        .watchPayables(companyId)
        .listen(
          (value) {
            if (_disposed || generation != _generation) return;
            payables = value;
            _payablesLoaded = true;
            _payablesError = null;
            _updateLoadState();
            _emit();
          },
          onError: (Object error) {
            if (_disposed || generation != _generation) return;
            payables = const [];
            _payablesLoaded = true;
            _payablesError = _message(error);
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
    loading = !_payablesLoaded || !_paymentsLoaded;
    if (!loading) {
      _timer?.cancel();
      loadError = _payablesError ?? _paymentsError;
    }
  }

  String _message(Object error) => error is PayableFailure
      ? error.message
      : 'Utang belum dapat diakses. Silakan coba lagi.';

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

  Future<bool> create(Payable payable, {ReceiptImage? receipt}) => _run(
    () => repository.create(companyId, payable, receipt: receipt),
    'Utang diajukan dan menunggu persetujuan Manager.',
  );

  Future<bool> update(
    Payable existing,
    Payable payable, {
    ReceiptImage? receipt,
    bool removeReceipt = false,
  }) {
    if (!existing.canModify(userId) || existing.id != payable.id) {
      return _denied();
    }
    return _run(
      () => repository.update(
        companyId,
        payable,
        receipt: receipt,
        removeReceipt: removeReceipt && existing.hasReceipt,
      ),
      'Utang diperbarui.',
    );
  }

  Future<bool> delete(Payable payable) {
    if (!payable.canModify(userId)) return _denied();
    return _run(
      () => repository.delete(
        companyId,
        payable.id,
        hasReceipt: payable.hasReceipt,
      ),
      'Utang dihapus.',
    );
  }

  /// Foto nota utang; galat dibiarkan naik agar UI dapat menampilkannya.
  Future<ReceiptImage?> loadReceipt(Payable payable) async {
    if (!payable.hasReceipt) return null;
    try {
      return await repository.fetchReceipt(companyId, payable.id);
    } catch (error) {
      throw PayableFailure(_message(error));
    }
  }

  Future<bool> approve(Payable payable) {
    if (!isManager || !payable.isPending) return _denied();
    return _run(
      () => repository.approve(companyId, payable.id),
      'Utang disetujui.',
    );
  }

  Future<bool> reject(Payable payable, String reason) {
    if (!isManager || !payable.isPending) return _denied();
    final error = validateRejectReason(reason);
    if (error != null) {
      actionError = error;
      _emit();
      return Future.value(false);
    }
    return _run(
      () => repository.reject(companyId, payable.id, reason.trim()),
      'Utang ditolak.',
    );
  }

  Future<bool> _denied() {
    actionError = 'Aksi tidak diizinkan untuk utang ini.';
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
