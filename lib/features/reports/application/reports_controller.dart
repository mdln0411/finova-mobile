import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../chart_of_accounts/domain/chart_account.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../cost_centers/domain/cost_center.dart';
import '../../ledger/domain/ledger_repository.dart';
import '../../payables/domain/payable.dart';
import '../../payables/domain/payables_repository.dart';
import '../../receivables/domain/receivable.dart';
import '../../receivables/domain/receivables_repository.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../domain/financial_report.dart';

/// Memuat transaksi approved, COA, piutang, dan utang, lalu menyusun
/// [FinancialReport] untuk periode terpilih (default: bulan berjalan).
class ReportsController extends ChangeNotifier {
  ReportsController({
    required this.ledgerRepository,
    required this.chartRepository,
    required this.receivablesRepository,
    required this.payablesRepository,
    required this.companyId,
    this.costCentersRepository,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    final now = _clock();
    from = dateOnly(DateTime(now.year, now.month));
    to = dateOnly(now);
    retry();
  }

  final LedgerRepository ledgerRepository;
  final ChartOfAccountsRepository chartRepository;
  final ReceivablesRepository receivablesRepository;
  final PayablesRepository payablesRepository;
  final String companyId;

  /// Opsional: tanpa repository, laporan cost center hanya berisi
  /// "Tanpa cost center" / "Cost center terhapus".
  final CostCentersRepository? costCentersRepository;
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
  List<CostCenter> _costCenters = const [];

  late DateTime from;
  late DateTime to;
  bool loading = true;
  String? loadError;
  FinancialReport? report;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  static Stream<T> _defer<T>(Stream<T> Function() create) async* {
    yield* create();
  }

  void setRange(DateTime start, DateTime end) {
    from = dateOnly(start);
    to = dateOnly(end);
    _update();
    _emit();
  }

  void retry() {
    if (_disposed) return;
    final generation = ++_generation;
    _cancel();
    _transactions = null;
    _accounts = null;
    _receivables = null;
    _payables = null;
    report = null;
    loading = true;
    loadError = null;
    _emit();
    _timer = Timer(timeout, () {
      if (_disposed || generation != _generation || !loading) return;
      loading = false;
      loadError =
          'Server belum merespons. Periksa koneksi lalu muat ulang laporan.';
      _emit();
    });

    void listen<T>(Stream<T> Function() create, void Function(T) assign) {
      _subscriptions.add(
        _defer(create).listen(
          (value) {
            if (_disposed || generation != _generation) return;
            assign(value);
            _update();
            _emit();
          },
          onError: (Object error) {
            if (_disposed || generation != _generation) return;
            _timer?.cancel();
            loading = false;
            report = null;
            loadError = 'Laporan belum dapat dimuat. Silakan coba lagi.';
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
    listen(
      () => payablesRepository.watchPayables(companyId),
      (v) => _payables = v,
    );

    // Nama cost center hanya pelengkap: kegagalannya tidak menggagalkan
    // laporan utama.
    final ccRepository = costCentersRepository;
    if (ccRepository != null) {
      _subscriptions.add(
        _defer(() => ccRepository.watchCostCenters(companyId)).listen((value) {
          if (_disposed || generation != _generation) return;
          _costCenters = value;
          _update();
          _emit();
        }, onError: (Object _) {}),
      );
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
    report = FinancialReportCalculator.build(
      accounts: accounts,
      transactions: transactions,
      receivables: receivables,
      payables: payables,
      costCenters: _costCenters,
      from: from,
      to: to,
    );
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
