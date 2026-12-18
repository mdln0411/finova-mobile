import 'package:finova/features/company/domain/company.dart';
import 'package:finova/features/transactions/application/transactions_controller.dart';
import 'package:finova/features/transactions/domain/cash_balance.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_transactions_repository.dart';

FinanceTransaction tx(
  String id, {
  required TransactionType type,
  required int amount,
  required DateTime date,
  TransactionStatus status = TransactionStatus.approved,
  String cash = '1100',
  String createdBy = 'finance-1',
}) => FinanceTransaction(
  id: id,
  type: type,
  amount: amount,
  date: date,
  description: id,
  cashAccountId: cash,
  categoryAccountId: type == TransactionType.income ? '4100' : '5900',
  status: status,
  createdBy: createdBy,
  createdAt: date.add(const Duration(hours: 8)),
);

void main() {
  final jan1 = DateTime.utc(2026, 1, 1);
  final jan10 = DateTime.utc(2026, 1, 10);
  final jan20 = DateTime.utc(2026, 1, 20);
  const income = TransactionType.income;
  const expense = TransactionType.expense;

  group('CashBalance.available', () {
    test('hanya transaksi approved pada akun yang sama yang dihitung', () {
      final items = [
        tx('in', type: income, amount: 1000000, date: jan1),
        tx('out', type: expense, amount: 300000, date: jan10),
        tx(
          'pending-in',
          type: income,
          amount: 5000000,
          date: jan10,
          status: TransactionStatus.pending,
        ),
        tx(
          'rejected-in',
          type: income,
          amount: 5000000,
          date: jan10,
          status: TransactionStatus.rejected,
        ),
        tx('bank', type: income, amount: 9000000, date: jan1, cash: '1200'),
      ];
      expect(
        CashBalance.available(
          items,
          cashAccountId: '1100',
          date: jan20,
          createdAt: jan20,
          id: 'new',
        ),
        700000,
      );
    });

    test('pengeluaran bertanggal mundur tidak boleh membuat saldo minus', () {
      // Kas: +1jt (1 Jan), -900rb (20 Jan). Saldo akhir 100rb.
      final items = [
        tx('in', type: income, amount: 1000000, date: jan1),
        tx('out', type: expense, amount: 900000, date: jan20),
      ];
      // Pengeluaran 10 Jan: saldo saat itu 1jt, tetapi tanggal 20 Jan
      // saldo hanya 100rb lagi, jadi batasnya 100rb.
      expect(
        CashBalance.available(
          items,
          cashAccountId: '1100',
          date: jan10,
          createdAt: jan10,
          id: 'new',
        ),
        100000,
      );
    });

    test('pengeluaran sebelum ada pemasukan: tersedia 0', () {
      final items = [tx('in', type: income, amount: 1000000, date: jan20)];
      expect(
        CashBalance.available(
          items,
          cashAccountId: '1100',
          date: jan10,
          createdAt: jan10,
          id: 'new',
        ),
        0,
      );
    });
  });

  group('CashBalance.shortfall', () {
    final items = [tx('in', type: income, amount: 500000, date: jan1)];

    String? check(TransactionType type, int amount) => CashBalance.shortfall(
      items,
      type: type,
      amount: amount,
      cashAccountId: '1100',
      date: jan10,
      createdAt: jan10,
      id: 'new',
    );

    test('pas sampai 0 boleh, lebih 1 rupiah ditolak', () {
      expect(check(expense, 500000), isNull);
      expect(check(expense, 500001), contains('tidak cukup'));
      expect(check(expense, 500001), contains('Rp 500.000'));
    });

    test('pemasukan tidak pernah dibatasi', () {
      expect(check(income, 999999999), isNull);
    });
  });

  group('TransactionsController', () {
    late FakeTransactionsRepository repo;

    setUp(() => repo = FakeTransactionsRepository(uid: 'manager-1'));
    tearDown(() => repo.dispose());

    Future<TransactionsController> create(CompanyRole role) async {
      final c = TransactionsController(
        repo,
        companyId: 'c',
        userId: role == CompanyRole.manager ? 'manager-1' : 'finance-1',
        role: role,
      );
      addTearDown(c.dispose);
      await pumpEventQueue();
      return c;
    }

    test('Manager tidak dapat menyetujui pengeluaran melebihi saldo', () async {
      repo.items = [
        tx('in', type: income, amount: 200000, date: jan1),
        tx(
          'big',
          type: expense,
          amount: 250000,
          date: jan10,
          status: TransactionStatus.pending,
        ),
        tx(
          'small',
          type: expense,
          amount: 150000,
          date: jan10,
          status: TransactionStatus.pending,
        ),
      ];
      final manager = await create(CompanyRole.manager);
      FinanceTransaction find(String id) =>
          manager.transactions.firstWhere((t) => t.id == id);

      expect(await manager.approve(find('big')), isFalse);
      expect(manager.actionError, contains('tidak cukup'));
      expect(repo.calls, isEmpty);

      expect(await manager.approve(find('small')), isTrue);
      await pumpEventQueue();
      // Sisa 50rb; pengeluaran 250rb tetap ditolak.
      expect(await manager.approve(find('big')), isFalse);
      expect(repo.calls, ['approve:small']);
    });

    test('Pemasukan disetujui dulu, lalu pengeluaran bisa disetujui', () async {
      repo.items = [
        tx(
          'in',
          type: income,
          amount: 1000000,
          date: jan1,
          status: TransactionStatus.pending,
        ),
        tx(
          'out',
          type: expense,
          amount: 400000,
          date: jan10,
          status: TransactionStatus.pending,
        ),
      ];
      final manager = await create(CompanyRole.manager);
      FinanceTransaction find(String id) =>
          manager.transactions.firstWhere((t) => t.id == id);

      expect(await manager.approve(find('out')), isFalse);
      expect(await manager.approve(find('in')), isTrue);
      await pumpEventQueue();
      expect(await manager.approve(find('out')), isTrue);
    });

    test(
      'Finance diperingatkan saat mengajukan pengeluaran tanpa saldo',
      () async {
        repo.items = [tx('in', type: income, amount: 100000, date: jan1)];
        final finance = await create(CompanyRole.finance);
        TransactionDraft draft(TransactionType type, int amount) =>
            TransactionDraft(
              type: type,
              amount: amount,
              date: jan10,
              description: 'Uji saldo',
              cashAccountId: '1100',
              categoryAccountId: type == income ? '4100' : '5900',
            );

        expect(await finance.create('x', draft(expense, 100001)), isFalse);
        expect(finance.actionError, contains('tidak cukup'));
        expect(await finance.create('y', draft(expense, 100000)), isTrue);
        // Pemasukan dan utang tidak dibatasi saldo.
        expect(await finance.create('z', draft(income, 999999999)), isTrue);
        expect(repo.calls, ['create:y', 'create:z']);
      },
    );
  });
}
