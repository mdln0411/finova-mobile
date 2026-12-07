import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../chart_of_accounts/domain/chart_account.dart';
import '../../payables/domain/payable.dart';
import '../../payables/domain/payables_repository.dart';
import '../../receivables/domain/receivable.dart';
import '../../receivables/domain/receivables_repository.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../domain/ledger_calculator.dart';
import '../domain/ledger_repository.dart';

/// Memuat transaksi `approved`, serta piutang dan utang bila repository-nya
/// diberikan, lalu menghitung ledger/saldo di memori. Piutang/utang yang
/// belum disetujui diabaikan oleh [LedgerCalculator].
class LedgerController extends ChangeNotifier {
  LedgerController(
    this.repository, {
    required this.companyId,
    this.receivablesRepository,
    this.payablesRepository,
  }) {
    retry();
  }
  final LedgerRepository repository;
  final ReceivablesRepository? receivablesRepository;
  final PayablesRepository? payablesRepository;
  final String companyId;
  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _timer;
  int _generation = 0;
  bool _disposed = false;
  bool loading = true;
  List<FinanceTransaction> transactions = const [];
  List<Receivable> receivables = const [];
  List<Payable> payables = const [];
  String? loadError;
  String? selectedAccountCode;
  DateTime? from;
  DateTime? to;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  void selectAccount(String? code) {
    selectedAccountCode = code;
    _emit();
  }

  void setRange(DateTime? start, DateTime? end) {
    from = start == null ? null : dateOnly(start);
    to = end == null ? null : dateOnly(end);
    _emit();
  }

  /// Ledger akun terpilih, atau null jika akun belum dipilih/tidak ditemukan.
  AccountLedger? ledgerFor(List<ChartAccount> accounts) {
    final account = accounts
        .where((a) => a.code == selectedAccountCode)
        .firstOrNull;
    if (account == null) return null;
    return LedgerCalculator.forAccount(
      account,
      transactions,
      receivables: receivables,
      payables: payables,
      from: from,
      to: to,
    );
  }

  Map<String, int> balancesFor(List<ChartAccount> accounts) =>
      LedgerCalculator.balances(
        accounts,
        transactions,
        receivables: receivables,
        payables: payables,
      );

  /// Menunda pembuatan stream sampai di-listen, sehingga error sinkron
  /// menjadi error stream biasa.
  static Stream<T> _defer<T>(Stream<T> Function() create) async* {
    yield* create();
  }

  void retry() {
    if (_disposed) return;
    final generation = ++_generation;
    _cancel();
    transactions = const [];
    receivables = const [];
    payables = const [];
    loading = true;
    loadError = null;
    _emit();
    _timer = Timer(const Duration(seconds: 25), () {
      if (_disposed || generation != _generation || !loading) return;
      loading = false;
      loadError =
          'Server belum merespons. Periksa koneksi lalu muat ulang buku besar.';
      _emit();
    });

    // Sumber yang belum memberi data pertama.
    final pending = <Object>{};
    void listen<T>(
      Object key,
      Stream<T> Function() create,
      void Function(T) assign,
    ) {
      pending.add(key);
      _subscriptions.add(
        _defer(create).listen(
          (value) {
            if (_disposed || generation != _generation) return;
            if (loadError != null) return;
            assign(value);
            pending.remove(key);
            if (pending.isEmpty) {
              _timer?.cancel();
              loading = false;
            }
            _emit();
          },
          onError: (Object error) {
            if (_disposed || generation != _generation) return;
            _timer?.cancel();
            transactions = const [];
            receivables = const [];
            payables = const [];
            loading = false;
            loadError = error is TransactionFailure
                ? error.message
                : 'Buku besar belum dapat diakses. Silakan coba lagi.';
            _emit();
          },
        ),
      );
    }

    listen(
      #transactions,
      () => repository.watchApprovedTransactions(companyId),
      (v) => transactions = v,
    );
    final ar = receivablesRepository;
    if (ar != null) {
      listen(
        #receivables,
        () => ar.watchReceivables(companyId),
        (v) => receivables = v,
      );
    }
    final ap = payablesRepository;
    if (ap != null) {
      listen(#payables, () => ap.watchPayables(companyId), (v) => payables = v);
    }
  }

  void _cancel() {
    _timer?.cancel();
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _cancel();
    super.dispose();
  }
}
