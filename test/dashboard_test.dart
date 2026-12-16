import 'package:finova/features/chart_of_accounts/domain/chart_account.dart';
import 'package:finova/features/chart_of_accounts/domain/default_chart_of_accounts.dart';
import 'package:finova/features/dashboard/application/dashboard_controller.dart';
import 'package:finova/features/dashboard/domain/dashboard_calculator.dart';
import 'package:finova/features/payables/domain/payable.dart';
import 'package:finova/features/receivables/domain/receivable.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:finova/app/theme/app_theme.dart';
import 'package:finova/features/company/domain/company.dart';
import 'package:finova/features/dashboard/presentation/dashboard_page.dart';
import 'package:finova/features/dashboard/presentation/widgets/finance_donut.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_chart_of_accounts_repository.dart';
import 'support/fake_company_repository.dart';
import 'support/fake_ledger_repository.dart';
import 'support/fake_receivables_repository.dart';
import 'support/fake_transactions_repository.dart';

FinanceTransaction tx(
  String id, {
  TransactionType type = TransactionType.expense,
  int amount = 100000,
  required DateTime date,
  String cash = '1100',
  String? receivableId,
  TransactionStatus status = TransactionStatus.approved,
}) => FinanceTransaction(
  id: id,
  type: type,
  amount: amount,
  date: date,
  description: 'Transaksi $id',
  cashAccountId: cash,
  categoryAccountId: type == TransactionType.income ? '4100' : '5900',
  receivableId: receivableId,
  status: status,
  createdBy: 'test-user',
  createdAt: date,
);

Receivable receivable(
  String id, {
  int amount = 500000,
  TransactionStatus status = TransactionStatus.approved,
}) => Receivable(
  id: id,
  customerName: 'Pelanggan $id',
  number: 'INV-$id',
  amount: amount,
  issueDate: DateTime.utc(2026, 11, 1),
  dueDate: DateTime.utc(2026, 11, 30),
  description: 'Tagihan $id',
  revenueAccountId: '4100',
  status: status,
  createdBy: 'test-user',
  createdAt: DateTime.utc(2026, 11, 1),
);

void main() {
  final today = DateTime(2026, 11, 28);

  test('data kosong menghasilkan nol tanpa aktivitas', () {
    final s = DashboardCalculator.build(
      accounts: defaultChartOfAccounts,
      transactions: const [],
      receivables: const [],
      today: today,
    );
    expect(s.period, 'November 2026');
    expect(s.hasCashAccounts, isTrue);
    expect(s.cashBalance, 0);
    expect(s.income, 0);
    expect(s.expense, 0);
    expect(s.activity, isEmpty);
    expect(s.recentTransactions, isEmpty);
  });

  test('sisa utang disetujui dihitung, pending dan lunas diabaikan', () {
    Payable bill(String id, int amount, TransactionStatus status) => Payable(
      id: id,
      supplierName: 'Pemasok',
      number: 'BILL-$id',
      amount: amount,
      issueDate: DateTime.utc(2026, 11, 1),
      dueDate: DateTime.utc(2026, 11, 30),
      description: 'Bahan',
      expenseAccountId: '5900',
      status: status,
      createdBy: 'test-user',
      createdAt: DateTime.utc(2026, 11, 1),
    );
    FinanceTransaction pay(String id, String payableId, int amount) =>
        FinanceTransaction(
          id: id,
          type: TransactionType.expense,
          amount: amount,
          date: DateTime.utc(2026, 11, 5),
          description: 'Bayar',
          cashAccountId: '1100',
          categoryAccountId: payableAccountCode,
          payableId: payableId,
          status: TransactionStatus.approved,
          createdBy: 'test-user',
          createdAt: DateTime.utc(2026, 11, 5),
        );
    final s = DashboardCalculator.build(
      accounts: defaultChartOfAccounts,
      transactions: [pay('t1', 'a', 100000), pay('t2', 'b', 200000)],
      receivables: const [],
      payables: [
        bill('a', 300000, TransactionStatus.approved),
        bill('b', 200000, TransactionStatus.approved),
        bill('c', 999, TransactionStatus.pending),
      ],
      today: today,
    );
    expect(s.payables, 200000);
    expect(s.payableCount, 1);
  });

  test('tanpa akun Kas/Bank, saldo ditandai belum tersedia', () {
    final s = DashboardCalculator.build(
      accounts: const [],
      transactions: const [],
      receivables: const [],
      today: today,
    );
    expect(s.hasCashAccounts, isFalse);
  });

  test('saldo semua periode, arus kas hanya bulan berjalan dan approved', () {
    final s = DashboardCalculator.build(
      accounts: defaultChartOfAccounts,
      transactions: [
        tx(
          'old',
          type: TransactionType.income,
          amount: 1000000,
          date: DateTime.utc(2026, 10, 15),
        ),
        tx(
          'in',
          type: TransactionType.income,
          amount: 700000,
          date: DateTime.utc(2026, 11, 3),
        ),
        tx(
          'out',
          amount: 200000,
          date: DateTime.utc(2026, 11, 20),
          cash: '1200',
        ),
        tx(
          'pending',
          type: TransactionType.income,
          amount: 999,
          date: DateTime.utc(2026, 11, 5),
          status: TransactionStatus.pending,
        ),
      ],
      receivables: const [],
      today: today,
    );
    expect(s.cashBalance, 1000000 + 700000 - 200000);
    expect(s.income, 700000);
    expect(s.expense, 200000);
    expect(s.activity.map((a) => a.label), [
      '01–07',
      '08–14',
      '15–21',
      '22–30',
    ]);
    expect(s.activity[0].income, 700000);
    expect(s.activity[2].expense, 200000);
  });

  test('transaksi terbaru urut tanggal menurun, dibatasi, nama kategori', () {
    final s = DashboardCalculator.build(
      accounts: defaultChartOfAccounts,
      transactions: [
        for (var d = 1; d <= 7; d++) tx('t$d', date: DateTime.utc(2026, 11, d)),
      ],
      receivables: const [],
      today: today,
    );
    expect(s.recentTransactions, hasLength(5));
    expect(s.recentTransactions.first.title, 'Transaksi t7');
    expect(s.recentTransactions.first.dateLabel, '7 Nov 2026');
    final category = defaultChartOfAccounts
        .firstWhere((a) => a.code == '5900')
        .name;
    expect(s.recentTransactions.first.category, category);
  });

  test('piutang: hanya approved dan sisa setelah pembayaran approved', () {
    final s = DashboardCalculator.build(
      accounts: defaultChartOfAccounts,
      transactions: [
        tx(
          'pay1',
          type: TransactionType.income,
          amount: 200000,
          date: DateTime.utc(2026, 11, 10),
          receivableId: 'a',
        ),
        tx(
          'pay2',
          type: TransactionType.income,
          amount: 300000,
          date: DateTime.utc(2026, 11, 10),
          receivableId: 'b',
        ),
      ],
      receivables: [
        receivable('a'),
        receivable('b', amount: 300000),
        receivable('c', status: TransactionStatus.pending),
      ],
      today: today,
    );
    expect(s.receivables, 300000);
    expect(s.receivableCount, 1);
  });

  group('DashboardController', () {
    late FakeLedgerRepository ledger;
    late FakeChartOfAccountsRepository chart;
    late FakeReceivablesRepository receivables;
    setUp(() {
      ledger = FakeLedgerRepository()
        ..items = [
          tx(
            'in',
            type: TransactionType.income,
            amount: 400000,
            date: DateTime.utc(2026, 11, 2),
          ),
        ];
      chart = FakeChartOfAccountsRepository()
        ..accounts = defaultChartOfAccounts;
      receivables = FakeReceivablesRepository();
    });
    tearDown(() async {
      await ledger.dispose();
      await receivables.dispose();
    });

    DashboardController create() => DashboardController(
      ledgerRepository: ledger,
      chartRepository: chart,
      receivablesRepository: receivables,
      companyId: 'c1',
      clock: () => today,
    );

    test('menyusun snapshot setelah semua sumber termuat', () async {
      final c = create();
      expect(c.loading, isTrue);
      await pumpEventQueue();
      expect(c.loading, isFalse);
      expect(c.loadError, isNull);
      expect(c.snapshot!.cashBalance, 400000);
      expect(c.snapshot!.income, 400000);
      c.dispose();
    });

    test('error sumber data menjadi pesan dan retry memulihkan', () async {
      chart.readFailure = const ChartOfAccountsFailure('gagal');
      final c = create();
      await pumpEventQueue();
      expect(c.loading, isFalse);
      expect(c.snapshot, isNull);
      expect(c.loadError, isNotNull);
      chart.readFailure = null;
      c.retry();
      await pumpEventQueue();
      expect(c.loadError, isNull);
      expect(c.snapshot, isNotNull);
      c.dispose();
    });
  });

  group('Keterangan transaksi pending di beranda', () {
    Future<void> pump(
      WidgetTester tester,
      FakeTransactionsRepository transactions,
      CompanyRole role,
    ) async {
      final ledger = FakeLedgerRepository();
      final receivables = FakeReceivablesRepository();
      addTearDown(ledger.dispose);
      addTearDown(receivables.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: DashboardPage(
              key: UniqueKey(),
              company: CompanyContext(company: testCompany.company, role: role),
              ledgerRepository: ledger,
              chartRepository: FakeChartOfAccountsRepository()
                ..accounts = defaultChartOfAccounts,
              receivablesRepository: receivables,
              transactionsRepository: transactions,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('muncul untuk transaksi pending, sesuai peran', (tester) async {
      final transactions = FakeTransactionsRepository()
        ..items = [
          tx(
            'p1',
            date: DateTime.utc(2026, 11, 2),
            status: TransactionStatus.pending,
          ),
          tx(
            'p2',
            date: DateTime.utc(2026, 11, 3),
            status: TransactionStatus.pending,
          ),
          tx('a1', date: DateTime.utc(2026, 11, 4)),
        ];
      await pump(tester, transactions, CompanyRole.manager);
      expect(find.text('2 transaksi menunggu persetujuan'), findsOneWidget);
      expect(
        find.text('Belum masuk saldo. Ketuk untuk menyetujui.'),
        findsOneWidget,
      );

      await pump(tester, transactions, CompanyRole.finance);
      expect(
        find.text('Belum masuk saldo sampai disetujui Manager.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('tersembunyi bila tidak ada pending atau gagal dimuat', (
      tester,
    ) async {
      final transactions = FakeTransactionsRepository()
        ..items = [tx('a1', date: DateTime.utc(2026, 11, 4))];
      await pump(tester, transactions, CompanyRole.manager);
      expect(find.textContaining('menunggu persetujuan'), findsNothing);

      final failing = FakeTransactionsRepository()
        ..readFailure = const TransactionFailure('Akses ditolak.');
      await pump(tester, failing, CompanyRole.manager);
      expect(find.textContaining('menunggu persetujuan'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Lingkaran ringkasan keuangan', () {
    Future<List<String>> pumpDonut(WidgetTester tester) async {
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: FinanceDonut(
                centerTitle: 'Ringkasan',
                centerSubtitle: 'Desember 2026',
                slices: [
                  const DonutSlice(
                    label: 'Pemasukan',
                    amount: 600000,
                    color: Colors.green,
                    caption: 'Masuk',
                  ),
                  const DonutSlice(
                    label: 'Pengeluaran',
                    amount: 200000,
                    color: Colors.pink,
                    caption: 'Keluar',
                  ),
                  DonutSlice(
                    label: 'Piutang',
                    amount: 150000,
                    color: Colors.purple,
                    caption: '1 tagihan',
                    onTap: () => opened.add('piutang'),
                  ),
                  const DonutSlice(
                    label: 'Utang',
                    amount: 50000,
                    color: Colors.orange,
                    caption: '1 utang',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return opened;
    }

    testWidgets('ketuk legenda menyorot potongan dan membuka detail', (
      tester,
    ) async {
      final opened = await pumpDonut(tester);
      expect(find.text('Desember 2026'), findsOneWidget);
      expect(find.text('60%'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('donut-Piutang')));
      await tester.pumpAndSettle();
      // Tengah lingkaran menampilkan pos terpilih dan porsinya.
      expect(find.text('15% dari total'), findsOneWidget);
      expect(find.text('Rp 150.000'), findsNWidgets(2));
      await tester.tap(find.text('Lihat detail piutang'));
      expect(opened, ['piutang']);

      // Ketuk lagi untuk kembali ke ringkasan.
      await tester.tap(find.byKey(const ValueKey('donut-Piutang')));
      await tester.pumpAndSettle();
      expect(find.text('Desember 2026'), findsOneWidget);
      expect(find.text('Lihat detail piutang'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ketuk potongan pada lingkaran memilih pos tersebut', (
      tester,
    ) async {
      await pumpDonut(tester);
      final circle = find.byKey(const ValueKey('donut-circle'));
      final box = tester.getRect(circle);
      // Pemasukan (60%) dimulai dari jam 12 searah jarum jam: titik di
      // kanan lingkaran (jam 3) termasuk potongan pemasukan.
      await tester.tapAt(Offset(box.right - 30, box.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('60% dari total'), findsOneWidget);
      // Ketuk tengah lingkaran: kembali ke ringkasan.
      await tester.tapAt(box.center);
      await tester.pumpAndSettle();
      expect(find.text('Desember 2026'), findsOneWidget);
    });
  });
}
