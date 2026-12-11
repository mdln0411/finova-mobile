import '../../chart_of_accounts/domain/chart_account.dart';
import '../../cost_centers/domain/cost_center.dart';
import '../../ledger/domain/ledger_calculator.dart';
import '../../payables/domain/payable.dart';
import '../../receivables/domain/receivable.dart';
import '../../transactions/domain/finance_transaction.dart';

/// Satu baris laporan: akun dan nilainya menurut saldo normal.
class ReportLine {
  const ReportLine({
    required this.code,
    required this.name,
    required this.amount,
  });
  final String code;
  final String name;
  final int amount;
}

/// Laba rugi untuk satu periode.
class IncomeStatement {
  const IncomeStatement({required this.revenues, required this.expenses});
  final List<ReportLine> revenues;
  final List<ReportLine> expenses;

  int get totalRevenue => _sum(revenues);
  int get totalExpense => _sum(expenses);
  int get netIncome => totalRevenue - totalExpense;
}

/// Neraca per tanggal akhir periode.
class BalanceSheet {
  const BalanceSheet({
    required this.assets,
    required this.liabilities,
    required this.equity,
    required this.retainedEarnings,
  });
  final List<ReportLine> assets;
  final List<ReportLine> liabilities;
  final List<ReportLine> equity;

  /// Akumulasi pendapatan dikurangi beban sampai tanggal neraca.
  final int retainedEarnings;

  int get totalAssets => _sum(assets);
  int get totalLiabilities => _sum(liabilities);
  int get totalEquity => _sum(equity) + retainedEarnings;
  int get totalLiabilitiesAndEquity => totalLiabilities + totalEquity;
  bool get isBalanced => totalAssets == totalLiabilitiesAndEquity;
}

/// Arus kas Kas/Bank selama periode, dikelompokkan per akun lawan.
class CashFlowStatement {
  const CashFlowStatement({
    required this.openingCash,
    required this.inflows,
    required this.outflows,
  });
  final int openingCash;
  final List<ReportLine> inflows;
  final List<ReportLine> outflows;

  int get totalInflow => _sum(inflows);
  int get totalOutflow => _sum(outflows);
  int get netCashFlow => totalInflow - totalOutflow;
  int get closingCash => openingCash + netCashFlow;
}

/// Pendapatan dan beban satu cost center selama periode.
class CostCenterLine {
  const CostCenterLine({
    required this.costCenterId,
    required this.name,
    required this.revenue,
    required this.expense,
    required this.transactionCount,
  });

  /// Null untuk transaksi tanpa cost center.
  final String? costCenterId;
  final String name;
  final int revenue;
  final int expense;
  final int transactionCount;

  int get net => revenue - expense;
}

/// Laba rugi per cost center. Hanya transaksi approved berkategori
/// Pendapatan (4xxx) atau Beban (5xxx); piutang/utang tidak punya cost
/// center sehingga tidak ikut, begitu pula pelunasannya.
class CostCenterStatement {
  const CostCenterStatement({required this.lines});
  final List<CostCenterLine> lines;

  int get totalRevenue => lines.fold(0, (s, l) => s + l.revenue);
  int get totalExpense => lines.fold(0, (s, l) => s + l.expense);
  int get totalNet => totalRevenue - totalExpense;
}

class FinancialReport {
  const FinancialReport({
    required this.from,
    required this.to,
    required this.incomeStatement,
    required this.balanceSheet,
    required this.cashFlow,
    this.costCenters = const CostCenterStatement(lines: []),
  });
  final DateTime from;
  final DateTime to;
  final IncomeStatement incomeStatement;
  final BalanceSheet balanceSheet;
  final CashFlowStatement cashFlow;
  final CostCenterStatement costCenters;
}

/// Label untuk transaksi tanpa cost center.
const noCostCenterLabel = 'Tanpa cost center';

int _sum(List<ReportLine> lines) => lines.fold(0, (s, l) => s + l.amount);

/// Menyusun laporan keuangan dari jurnal approved (pure Dart, tidak
/// menyimpan apa pun). [from] dan [to] inklusif per tanggal.
abstract final class FinancialReportCalculator {
  static FinancialReport build({
    required List<ChartAccount> accounts,
    required Iterable<FinanceTransaction> transactions,
    Iterable<Receivable> receivables = const [],
    Iterable<Payable> payables = const [],
    Iterable<CostCenter> costCenters = const [],
    required DateTime from,
    required DateTime to,
  }) {
    final start = dateOnly(from);
    final end = dateOnly(to);
    final byCode = {for (final a in accounts) a.code: a};
    final journal = LedgerCalculator.journal(
      transactions,
      receivables: receivables,
      payables: payables,
    ).where((l) => !l.date.isAfter(end)).toList();

    // Mutasi bersih (debit - kredit) per akun.
    final periodDelta = <String, int>{};
    final cumulativeDelta = <String, int>{};
    void add(Map<String, int> map, String code, int value) =>
        map[code] = (map[code] ?? 0) + value;
    for (final line in journal) {
      add(cumulativeDelta, line.debitAccountId, line.amount);
      add(cumulativeDelta, line.creditAccountId, -line.amount);
      if (!line.date.isBefore(start)) {
        add(periodDelta, line.debitAccountId, line.amount);
        add(periodDelta, line.creditAccountId, -line.amount);
      }
    }

    String nameOf(String code) => byCode[code]?.name ?? 'Akun $code';
    List<ReportLine> linesOf(Map<String, int> delta, String prefix) {
      final debitNormal = prefix == '1' || prefix == '5';
      final result = [
        for (final e in delta.entries)
          if (e.key.startsWith(prefix) && e.value != 0)
            ReportLine(
              code: e.key,
              name: nameOf(e.key),
              amount: debitNormal ? e.value : -e.value,
            ),
      ]..sort((a, b) => a.code.compareTo(b.code));
      return result;
    }

    final income = IncomeStatement(
      revenues: linesOf(periodDelta, '4'),
      expenses: linesOf(periodDelta, '5'),
    );
    final cumulativeIncome = IncomeStatement(
      revenues: linesOf(cumulativeDelta, '4'),
      expenses: linesOf(cumulativeDelta, '5'),
    );
    final balance = BalanceSheet(
      assets: linesOf(cumulativeDelta, '1'),
      liabilities: linesOf(cumulativeDelta, '2'),
      equity: linesOf(cumulativeDelta, '3'),
      retainedEarnings: cumulativeIncome.netIncome,
    );

    final cashCodes = {for (final a in cashBankAccounts(accounts)) a.code};
    var opening = 0;
    final inflow = <String, int>{};
    final outflow = <String, int>{};
    for (final line in journal) {
      final cashDebit = cashCodes.contains(line.debitAccountId);
      final cashCredit = cashCodes.contains(line.creditAccountId);
      if (cashDebit == cashCredit) continue; // bukan kas, atau pindah buku
      if (line.date.isBefore(start)) {
        opening += cashDebit ? line.amount : -line.amount;
      } else if (cashDebit) {
        add(inflow, line.creditAccountId, line.amount);
      } else {
        add(outflow, line.debitAccountId, line.amount);
      }
    }
    List<ReportLine> flowLines(Map<String, int> map) => [
      for (final e in map.entries)
        ReportLine(code: e.key, name: nameOf(e.key), amount: e.value),
    ]..sort((a, b) => a.code.compareTo(b.code));

    return FinancialReport(
      from: start,
      to: end,
      incomeStatement: income,
      balanceSheet: balance,
      cashFlow: CashFlowStatement(
        openingCash: opening,
        inflows: flowLines(inflow),
        outflows: flowLines(outflow),
      ),
      costCenters: _costCenterStatement(transactions, costCenters, start, end),
    );
  }

  static CostCenterStatement _costCenterStatement(
    Iterable<FinanceTransaction> transactions,
    Iterable<CostCenter> costCenters,
    DateTime start,
    DateTime end,
  ) {
    final names = {for (final c in costCenters) c.id: c.name};
    final revenue = <String?, int>{};
    final expense = <String?, int>{};
    final count = <String?, int>{};
    for (final tx in transactions) {
      if (tx.status != TransactionStatus.approved) continue;
      final date = dateOnly(tx.date);
      if (date.isBefore(start) || date.isAfter(end)) continue;
      final category = tx.categoryAccountId;
      final key = tx.costCenterId;
      if (tx.type == TransactionType.income && category.startsWith('4')) {
        revenue[key] = (revenue[key] ?? 0) + tx.amount;
      } else if (tx.type == TransactionType.expense &&
          category.startsWith('5')) {
        expense[key] = (expense[key] ?? 0) + tx.amount;
      } else {
        continue;
      }
      count[key] = (count[key] ?? 0) + 1;
    }
    final lines =
        [
          for (final key in count.keys)
            CostCenterLine(
              costCenterId: key,
              name: key == null
                  ? noCostCenterLabel
                  : names[key] ?? 'Cost center terhapus',
              revenue: revenue[key] ?? 0,
              expense: expense[key] ?? 0,
              transactionCount: count[key]!,
            ),
        ]..sort((a, b) {
          // Tanpa cost center selalu di akhir.
          if ((a.costCenterId == null) != (b.costCenterId == null)) {
            return a.costCenterId == null ? 1 : -1;
          }
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
    return CostCenterStatement(lines: lines);
  }
}
