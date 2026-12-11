import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/notifications/due_reminders.dart';
import '../../chart_of_accounts/domain/chart_account.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../ledger/domain/ledger_repository.dart';
import '../../payables/domain/payable.dart';
import '../../payables/domain/payables_repository.dart';
import '../../receivables/domain/receivable.dart';
import '../../receivables/domain/receivables_repository.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../domain/dashboard_calculator.dart';
import '../domain/dashboard_snapshot.dart';

/// Memuat transaksi approved, akun COA, piutang, dan utang, lalu menyusun
/// [DashboardSnapshot]. Gagal di satu sumber membuat dashboard menampilkan
/// pesan dan tombol coba lagi, bukan crash.
class DashboardController extends ChangeNotifier {
  DashboardController({
    required this.ledgerRepository,
    required this.chartRepository,
    required this.receivablesRepository,
    this.payablesRepository,
    required this.companyId,
    this.reminders,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    retry();
  }

  final LedgerRepository ledgerRepository;
  final ChartOfAccountsRepository chartRepository;
  final ReceivablesRepository receivablesRepository;
  final PayablesRepository? payablesRepository;
  final String companyId;

  /// Opsional: menjadwalkan notifikasi jatuh tempo setiap data tagihan berubah.
  final ReminderNotifier? reminders;
  final DateTime Function() _clock;

  static const timeout = Duration(seconds: 25);

  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _timer;
  int _generation = 0;
  bool _disposed = false;

  List<FinanceTransaction>? _transactions;
  List<ChartAccount>? _accounts;
  List<Receivable>? _receivables;
  List<Payable>? _payables;

  bool loading = true;
  String? loadError;
  DashboardSnapshot? snapshot;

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
    // Tanpa repository utang, dashboard tetap jalan dengan utang kosong.
    _payables = payablesRepository == null ? const [] : null;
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
    final ap = payablesRepository;
    if (ap != null) {
      listen(() => ap.watchPayables(companyId), (v) => _payables = v);
    }
  }

  void _update() {
    if (loadError != null) return;
    final transactions = _transactions;
    final accounts = _accounts;
    final receivables = _receivables;
    final payables = _payables;
    if (transactions == null ||
        accounts == null ||
        receivables == null ||
        payables == null) {
      return;
    }
    _timer?.cancel();
    loading = false;
    snapshot = DashboardCalculator.build(
      accounts: accounts,
      transactions: transactions,
      receivables: receivables,
      payables: payables,
      today: _clock(),
    );
    final notifier = reminders;
    if (notifier != null) {
      unawaited(
        notifier.sync(
          DueReminderPlanner.plan(
            receivables: receivables,
            payables: payables,
            transactions: transactions,
            now: _clock(),
          ),
        ),
      );
    }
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
