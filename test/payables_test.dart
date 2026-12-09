import 'package:finova/app/theme/app_theme.dart';
import 'package:finova/features/chart_of_accounts/domain/default_chart_of_accounts.dart';
import 'package:finova/features/company/domain/company.dart';
import 'package:finova/features/payables/application/payables_controller.dart';
import 'package:finova/features/payables/domain/payable.dart';
import 'package:finova/features/payables/domain/payable_status.dart';
import 'package:finova/features/payables/presentation/payables_page.dart';
import 'package:finova/features/transactions/domain/bill.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_chart_of_accounts_repository.dart';
import 'support/fake_company_repository.dart';
import 'support/fake_payables_repository.dart';
import 'support/fake_transactions_repository.dart';

void main() {
  test('Payable calculates payments and required status labels', () {
    final payable = samplePayable(
      status: TransactionStatus.approved,
      dueDate: DateTime.now().add(const Duration(days: 2)),
      amount: 100000,
    );
    FinanceTransaction payment(
      String id,
      int amount,
      TransactionStatus status,
    ) => FinanceTransaction(
      id: id,
      type: TransactionType.expense,
      amount: amount,
      date: DateTime.now(),
      description: 'Pembayaran $id',
      cashAccountId: '1100',
      categoryAccountId: '2100',
      status: status,
      createdBy: 'finance',
      createdAt: DateTime.now(),
      payableId: payable.id,
    );
    final pendingPayment = payment('pending', 20000, TransactionStatus.pending);
    final approvedPayment = payment(
      'approved',
      40000,
      TransactionStatus.approved,
    );
    final settlement = payable.settlement([pendingPayment, approvedPayment]);
    expect(settlement.remaining, 60000);
    expect(
      payable
          .paymentsFrom([pendingPayment, approvedPayment])
          .map((tx) => tx.id),
      containsAll(['pending', 'approved']),
    );
    expect(payable.statusLabel(settlement), 'Sebagian');
    expect(
      payable.statusLabel(
        payable.settlement([
          payment('paid', 100000, TransactionStatus.approved),
        ]),
      ),
      'Lunas',
    );
    expect(
      payable.statusLabel(
        payable.settlement(const []),
        today: DateTime.now().add(const Duration(days: 3)),
      ),
      'Terlambat',
    );
    expect(
      samplePayable().statusLabel(const BillSettlement(amount: 1, paid: 0)),
      'Menunggu persetujuan',
    );
    expect(
      samplePayable(status: TransactionStatus.approved).statusLabel(
        const BillSettlement(amount: 1, paid: 0),
        today: DateTime.utc(2026, 3, 1),
      ),
      'Belum dibayar',
    );

    final invalid = Payable(
      id: 'draft',
      supplierName: ' ',
      number: 'BILL-001',
      amount: 10,
      issueDate: DateTime.utc(2026, 3, 1),
      dueDate: DateTime.utc(2026, 3, 1),
      description: 'Pembelian',
      expenseAccountId: '5900',
      status: TransactionStatus.pending,
      createdBy: 'finance',
      createdAt: DateTime.utc(2026, 3, 1),
    );
    expect(
      invalid.validate(accounts: defaultChartOfAccounts),
      contains('Nama pemasok'),
    );
    final valid = samplePayable(
      issueDate: DateTime.now(),
      dueDate: DateTime.now(),
    );
    expect(valid.validate(accounts: defaultChartOfAccounts), isNull);
  });

  test(
    'Controller membatasi edit milik sendiri dan keputusan ke Manager',
    () async {
      final repository = FakePayablesRepository()..items = [samplePayable()];
      addTearDown(repository.dispose);
      final finance = PayablesController(
        repository,
        companyId: 'company',
        userId: 'test-user',
        role: CompanyRole.finance,
      );
      addTearDown(finance.dispose);
      await pumpEventQueue();
      final payable = finance.payables.first;
      expect(await finance.approve(payable), isFalse);
      expect(repository.calls, isEmpty);
      expect(
        await finance.update(
          samplePayable(createdBy: 'other'),
          samplePayable(createdBy: 'other'),
        ),
        isFalse,
      );
      expect(await finance.delete(samplePayable(createdBy: 'other')), isFalse);
      expect(
        await finance.update(payable, samplePayable(id: payable.id)),
        isTrue,
      );
      expect(await finance.delete(finance.payables.first), isTrue);

      repository.items = [samplePayable()];
      final manager = PayablesController(
        repository,
        companyId: 'company',
        userId: 'manager',
        role: CompanyRole.manager,
      );
      addTearDown(manager.dispose);
      await pumpEventQueue();
      final pending = manager.payables.first;
      expect(await manager.reject(pending, ' '), isFalse);
      expect(manager.actionError, contains('Alasan'));
      expect(await manager.approve(pending), isTrue);
      expect(repository.calls, ['update:p1', 'delete:p1', 'approve:p1']);
    },
  );

  Future<(FakePayablesRepository, FakeTransactionsRepository)> pumpPage(
    WidgetTester tester, {
    required CompanyRole role,
    required List<Payable> payables,
  }) async {
    final repository = FakePayablesRepository()..items = payables;
    final transactions = FakeTransactionsRepository();
    final chart = FakeChartOfAccountsRepository()
      ..accounts = defaultChartOfAccounts;
    addTearDown(repository.dispose);
    addTearDown(transactions.dispose);
    addTearDown(chart.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: PayablesPage(
            company: CompanyContext(company: testCompany.company, role: role),
            userId: role == CompanyRole.manager ? 'manager' : 'test-user',
            repository: repository,
            transactionsRepository: transactions,
            chartRepository: chart,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (repository, transactions);
  }

  testWidgets('Halaman Utang menampilkan status dan jatuh tempo', (
    tester,
  ) async {
    await pumpPage(
      tester,
      role: CompanyRole.finance,
      payables: [
        samplePayable(
          id: 'soon',
          status: TransactionStatus.approved,
          dueDate: DateTime.now().add(const Duration(days: 3)),
        ),
        samplePayable(
          id: 'late',
          status: TransactionStatus.approved,
          dueDate: DateTime.now().subtract(const Duration(days: 1)),
        ),
        samplePayable(),
      ],
    );
    await tester.dragUntilVisible(
      find.text('Semua utang'),
      find.byType(ListView),
      const Offset(0, -180),
    );
    expect(find.text('Jatuh tempo ≤ 7 hari'), findsOneWidget);
    expect(find.text('Terlambat'), findsWidgets);
    expect(find.text('Semua utang'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('Menunggu persetujuan'),
      find.byType(ListView),
      const Offset(0, -180),
    );
    expect(find.text('Pemasok Finova'), findsWidgets);
    expect(find.text('Menunggu persetujuan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Finance mengajukan utang dengan akun Beban', (tester) async {
    final page = await pumpPage(
      tester,
      role: CompanyRole.finance,
      payables: const [],
    );
    await tester.tap(find.text('Tambah utang'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama pemasok'),
      'Pemasok Baru',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nomor tagihan'),
      'BILL-200',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Jumlah (Rp)'),
      '200000',
    );
    await tester.tap(find.text('Akun Beban'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5100 · Harga pokok penjualan').last);
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.widgetWithText(TextField, 'Keterangan'),
      find.byType(ListView).last,
      const Offset(0, -180),
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Keterangan'),
      'Pembelian persediaan',
    );
    await tester.dragUntilVisible(
      find.text('Ajukan utang'),
      find.byType(ListView).last,
      const Offset(0, -180),
    );
    await tester.tap(find.text('Ajukan utang'));
    await tester.pumpAndSettle();
    expect(page.$1.calls, ['create:payable-1']);
    expect(page.$1.items.single.expenseAccountId, '5100');
    expect(page.$1.items.single.status, TransactionStatus.pending);
  });

  testWidgets('Manager menyetujui utang dan Finance mengajukan pembayaran', (
    tester,
  ) async {
    final approvalPage = await pumpPage(
      tester,
      role: CompanyRole.manager,
      payables: [samplePayable()],
    );
    await tester.ensureVisible(find.text('Pemasok Finova').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pemasok Finova').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Setujui'));
    await tester.pumpAndSettle();
    expect(approvalPage.$1.calls, ['approve:p1']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final paymentPage = await pumpPage(
      tester,
      role: CompanyRole.finance,
      payables: [
        samplePayable(
          status: TransactionStatus.approved,
          dueDate: DateTime.now().add(const Duration(days: 3)),
        ),
      ],
    );
    await tester.ensureVisible(find.text('Pemasok Finova').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pemasok Finova').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Catat pembayaran'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Catat pembayaran'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '25000');
    await tester.tap(find.text('Ajukan pembayaran'));
    await tester.pumpAndSettle();
    expect(paymentPage.$2.calls, ['create:tx-1']);
    expect(paymentPage.$2.items.single.payableId, 'p1');
    expect(paymentPage.$2.items.single.type, TransactionType.expense);
    expect(paymentPage.$2.items.single.categoryAccountId, '2100');
    expect(tester.takeException(), isNull);
  });
}
