import 'package:finova/features/chart_of_accounts/domain/default_chart_of_accounts.dart';
import 'package:finova/features/cost_centers/domain/cost_center.dart';
import 'package:finova/features/payables/domain/payable.dart';
import 'package:finova/features/receivables/domain/receivable.dart';
import 'package:finova/features/reports/domain/financial_report.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:flutter_test/flutter_test.dart';

FinanceTransaction tx(
  String id, {
  required TransactionType type,
  required int amount,
  required DateTime date,
  String? category,
  String? receivableId,
  String? payableId,
  String? costCenterId,
  TransactionStatus status = TransactionStatus.approved,
}) => FinanceTransaction(
  id: id,
  type: type,
  amount: amount,
  date: date,
  description: 'Transaksi $id',
  cashAccountId: '1100',
  categoryAccountId:
      category ?? (type == TransactionType.income ? '4100' : '5900'),
  receivableId: receivableId,
  payableId: payableId,
  costCenterId: costCenterId,
  status: status,
  createdBy: 'u',
  createdAt: date,
);

void main() {
  final oct = DateTime.utc(2026, 10, 15);
  final nov = DateTime.utc(2026, 11, 10);
  final from = DateTime.utc(2026, 11, 1);
  final to = DateTime.utc(2026, 11, 30);

  test('data kosong menghasilkan laporan nol dan seimbang', () {
    final r = FinancialReportCalculator.build(
      accounts: defaultChartOfAccounts,
      transactions: const [],
      from: from,
      to: to,
    );
    expect(r.incomeStatement.netIncome, 0);
    expect(r.balanceSheet.totalAssets, 0);
    expect(r.balanceSheet.isBalanced, isTrue);
    expect(r.cashFlow.closingCash, 0);
  });

  test('laba rugi hanya periode, neraca dan kas kumulatif', () {
    final r = FinancialReportCalculator.build(
      accounts: defaultChartOfAccounts,
      transactions: [
        tx('a', type: TransactionType.income, amount: 1000000, date: oct),
        tx('b', type: TransactionType.income, amount: 500000, date: nov),
        tx('c', type: TransactionType.expense, amount: 200000, date: nov),
        tx(
          'x',
          type: TransactionType.expense,
          amount: 999,
          date: nov,
          status: TransactionStatus.pending,
        ),
        tx(
          'future',
          type: TransactionType.income,
          amount: 7,
          date: DateTime.utc(2026, 12, 1),
        ),
      ],
      from: from,
      to: to,
    );
    expect(r.incomeStatement.totalRevenue, 500000);
    expect(r.incomeStatement.totalExpense, 200000);
    expect(r.incomeStatement.netIncome, 300000);

    expect(r.balanceSheet.totalAssets, 1300000);
    expect(r.balanceSheet.retainedEarnings, 1300000);
    expect(r.balanceSheet.isBalanced, isTrue);

    expect(r.cashFlow.openingCash, 1000000);
    expect(r.cashFlow.totalInflow, 500000);
    expect(r.cashFlow.totalOutflow, 200000);
    expect(r.cashFlow.closingCash, 1300000);
  });

  test('piutang dan utang masuk neraca; pelunasan masuk arus kas', () {
    final r = FinancialReportCalculator.build(
      accounts: defaultChartOfAccounts,
      transactions: [
        tx(
          'pay-ar',
          type: TransactionType.income,
          amount: 300000,
          date: nov,
          category: receivableAccountCode,
          receivableId: 'r1',
        ),
        tx(
          'pay-ap',
          type: TransactionType.expense,
          amount: 100000,
          date: nov,
          category: payableAccountCode,
          payableId: 'p1',
        ),
      ],
      receivables: [
        Receivable(
          id: 'r1',
          customerName: 'Pelanggan',
          number: 'INV-1',
          amount: 800000,
          issueDate: nov,
          dueDate: to,
          description: 'Jasa',
          revenueAccountId: '4100',
          status: TransactionStatus.approved,
          createdBy: 'u',
          createdAt: nov,
        ),
      ],
      payables: [
        Payable(
          id: 'p1',
          supplierName: 'Pemasok',
          number: 'BILL-1',
          amount: 250000,
          issueDate: nov,
          dueDate: to,
          description: 'Bahan',
          expenseAccountId: '5900',
          status: TransactionStatus.approved,
          createdBy: 'u',
          createdAt: nov,
        ),
      ],
      from: from,
      to: to,
    );
    final sheet = r.balanceSheet;
    expect(r.incomeStatement.netIncome, 800000 - 250000);
    expect(sheet.totalLiabilities, 150000);
    expect(sheet.totalAssets, 200000 + 500000);
    expect(sheet.isBalanced, isTrue);
    expect(r.cashFlow.inflows.single.code, receivableAccountCode);
    expect(r.cashFlow.outflows.single.code, payableAccountCode);
    expect(r.cashFlow.closingCash, 200000);
  });

  test('laba rugi per cost center hanya transaksi periode', () {
    final r = FinancialReportCalculator.build(
      accounts: defaultChartOfAccounts,
      costCenters: const [
        CostCenter(id: 'cc-b', name: 'Cabang Bandung', isActive: true),
        CostCenter(id: 'cc-a', name: 'Proyek Alpha', isActive: false),
      ],
      transactions: [
        tx(
          '1',
          type: TransactionType.income,
          amount: 900,
          date: nov,
          costCenterId: 'cc-a',
        ),
        tx(
          '2',
          type: TransactionType.expense,
          amount: 400,
          date: nov,
          costCenterId: 'cc-a',
        ),
        tx(
          '3',
          type: TransactionType.expense,
          amount: 250,
          date: nov,
          costCenterId: 'cc-b',
        ),
        tx('4', type: TransactionType.income, amount: 100, date: nov),
        tx(
          '5',
          type: TransactionType.income,
          amount: 70,
          date: nov,
          costCenterId: 'hilang',
        ),
        // Di luar periode, pending, dan pelunasan piutang diabaikan.
        tx(
          '6',
          type: TransactionType.income,
          amount: 1,
          date: oct,
          costCenterId: 'cc-a',
        ),
        tx(
          '7',
          type: TransactionType.income,
          amount: 1,
          date: nov,
          costCenterId: 'cc-a',
          status: TransactionStatus.pending,
        ),
        tx(
          '8',
          type: TransactionType.income,
          amount: 1,
          date: nov,
          costCenterId: 'cc-a',
          category: receivableAccountCode,
          receivableId: 'r',
        ),
      ],
      from: from,
      to: to,
    );
    final lines = r.costCenters.lines;
    expect(lines.map((l) => l.name), [
      'Cabang Bandung',
      'Cost center terhapus',
      'Proyek Alpha',
      noCostCenterLabel,
    ]);
    expect(lines[0].net, -250);
    expect(lines[2].revenue, 900);
    expect(lines[2].expense, 400);
    expect(lines[2].transactionCount, 2);
    expect(lines[3].revenue, 100);
    expect(r.costCenters.totalNet, r.incomeStatement.netIncome);
  });
}
