import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../chart_of_accounts/domain/chart_account.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../ledger/domain/ledger_repository.dart';
import '../../receivables/domain/receivable.dart';
import '../../receivables/domain/receivables_repository.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../domain/dashboard_calculator.dart';
import '../domain/dashboard_snapshot.dart';

/// Memuat transaksi approved, akun COA, dan piutang, lalu menyusun
/// [DashboardSnapshot]. Gagal di satu sumber membuat dashboard menampilkan
/// pesan dan tombol coba lagi, bukan crash.
class DashboardController extends ChangeNotifier {
  DashboardController({
    required this.ledgerRepository,
    required this.chartRepository,
    required this.receivablesRepository,
    required this.companyId,
    this.bookkeepingStartDate,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    retry();
  }

  final LedgerRepository ledgerRepository;
  final ChartOfAccountsRepository chartRepository;
  final ReceivablesRepository receivablesRepository;
  final String companyId;

  /// Batas mundur periode: tidak bisa sebelum bulan mulai pembukuan.
  final DateTime? bookkeepingStartDate;
  final DateTime Function() _clock;

  static const timeout = Duration(seconds: 25);

  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _timer;
  int _generation = 0;
  bool _disposed = false;

  List<FinanceTransaction>? _transactions;
  List<ChartAccount>? _accounts;
  List<Receivable>? _receivables;

  bool loading = true;
  String? loadError;
  DashboardSnapshot? snapshot;

  /// Bulan yang ditampilkan; null berarti bulan berjalan.
  DateTime? _period;

  DateTime get period {
    final now = _clock();
    return _period ?? DateTime(now.year, now.month);
  }

  /// Tidak boleh maju melewati bulan berjalan.
  bool get canGoNext {
    final now = _clock();
    final p = period;
    return p.year < now.year || (p.year == now.year && p.month < now.month);
  }

  bool get canGoPrevious {
    final start = bookkeepingStartDate;
    if (start == null) return true;
    final p = period;
    return p.year > start.year ||
        (p.year == start.year && p.month > start.month);
  }

  void previousMonth() {
    if (canGoPrevious) {
      _setPeriod(DateTime(period.year, period.month - 1));
    }
  }

  void nextMonth() {
    if (canGoNext) _setPeriod(DateTime(period.year, period.month + 1));
  }

  void _setPeriod(DateTime value) {
    _period = value;
    _update();
    _emit();
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  /// Menunda pembuatan stream sampai di-listen, sehingga error sinkron
  /// (mis. Firebase belum siap) menjadi error stream biasa.
  static Stream<T> _defer<T>(Stream<T> Function() create) async* {
    yield* create();
  }

  void retry() {
    if (_disposed) return;
    final generation = ++_generation;
    _cancel();
    _transactions = null;
    _accounts = null;
    _receivables = null;
    snapshot = null;
    loading = true;
    loadError = null;
    _emit();
    _timer = Timer(timeout, () {
      if (_disposed || generation != _generation || !loading) return;
      loading = false;
      loadError =
          'Server belum merespons. Periksa koneksi lalu muat ulang dashboard.';
      _emit();
    });

    void listen<T>(Stream<T> Function() create, void Function(T) assign) {
      _subscriptions.add(
        _defer(create).listen(
          (value) {
            if (_disposed || generation != _generation) return;
            assign(value);
            _update();
          },
          onError: (Object error) {
            if (_disposed || generation != _generation) return;
            _timer?.cancel();
            loading = false;
            snapshot = null;
            loadError = 'Ringkasan belum dapat dimuat. Silakan coba lagi.';
            _emit();
          },
        ),
      );
    }

    listen(
      () => ledgerRepository.watchApprovedTransactions(companyId),
      (v) => _transactions = v,
    );
    listen(
      () => chartRepository.watchAccounts(companyId),
      (v) => _accounts = v,
    );
    listen(
      () => receivablesRepository.watchReceivables(companyId),
      (v) => _receivables = v,
    );
  }

  void _update() {
    if (loadError != null) return;
    final transactions = _transactions;
    final accounts = _accounts;
    final receivables = _receivables;
    if (transactions == null || accounts == null || receivables == null) {
      return;
    }
    _timer?.cancel();
    loading = false;
    snapshot = DashboardCalculator.build(
      accounts: accounts,
      transactions: transactions,
      receivables: receivables,
      today: _clock(),
      period: period,
    );
    _emit();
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
