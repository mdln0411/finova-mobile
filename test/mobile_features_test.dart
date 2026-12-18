import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:finova/core/notifications/due_reminders.dart';
import 'package:finova/features/chart_of_accounts/domain/default_chart_of_accounts.dart';
import 'package:finova/features/company/domain/company.dart';
import 'package:finova/features/cost_centers/domain/cost_center.dart';
import 'package:finova/features/dashboard/application/dashboard_controller.dart';
import 'package:finova/features/dashboard/domain/dashboard_calculator.dart';
import 'package:finova/features/transactions/application/transactions_controller.dart';
import 'package:finova/features/transactions/data/transaction_codec.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:finova/features/transactions/domain/transaction_receipt.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_chart_of_accounts_repository.dart';
import 'support/fake_ledger_repository.dart';
import 'support/fake_payables_repository.dart';
import 'support/fake_receivables_repository.dart';
import 'support/fake_transactions_repository.dart';

final _jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);

TransactionDraft _draft({String? costCenterId}) => TransactionDraft(
  type: TransactionType.expense,
  amount: 50000,
  date: DateTime.utc(2026, 3, 2),
  description: 'Beli bensin',
  cashAccountId: '1100',
  categoryAccountId: '5500',
  costCenterId: costCenterId,
);

void main() {
  group('Foto bukti', () {
    test('deteksi format dari byte awal, bukan ekstensi', () {
      expect(detectImageType(_jpeg), 'image/jpeg');
      expect(
        detectImageType(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0])),
        'image/png',
      );
      expect(
        detectImageType(
          Uint8List.fromList([
            ...[0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0],
            ...[0x57, 0x45, 0x42, 0x50],
          ]),
        ),
        'image/webp',
      );
      expect(
        detectImageType(Uint8List.fromList([0x25, 0x50, 0x44, 0x46])),
        isNull,
      );
    });

    test('menolak file bukan gambar dan foto terlalu besar', () {
      final (pdf, pdfError) = ReceiptImage.fromBytes(
        Uint8List.fromList([0x25, 0x50, 0x44, 0x46]),
      );
      expect(pdf, isNull);
      expect(pdfError, contains('Format foto'));

      final huge = Uint8List(ReceiptLimits.maxBase64Length)
        ..setAll(0, [0xFF, 0xD8, 0xFF]);
      final (big, bigError) = ReceiptImage.fromBytes(huge);
      expect(big, isNull);
      expect(bigError, contains('terlalu besar'));

      final (ok, okError) = ReceiptImage.fromBytes(_jpeg);
      expect(okError, isNull);
      expect(ok!.bytes, _jpeg);
    });

    test('buat, lihat, hapus foto bukti lewat controller', () async {
      final repo = FakeTransactionsRepository()..items = [openingCash()];
      addTearDown(repo.dispose);
      final controller = TransactionsController(
        repo,
        companyId: 'c1',
        userId: 'test-user',
        role: CompanyRole.finance,
      );
      addTearDown(controller.dispose);
      final (receipt, _) = ReceiptImage.fromBytes(_jpeg);

      expect(
        await controller.create('tx-1', _draft(), receipt: receipt),
        isTrue,
      );
      FinanceTransaction created() =>
          repo.items.singleWhere((t) => t.id == 'tx-1');
      var tx = created();
      expect(tx.hasReceipt, isTrue);
      expect((await controller.loadReceipt(tx))!.contentType, 'image/jpeg');

      expect(
        await controller.update(tx, tx.toDraft(), removeReceipt: true),
        isTrue,
      );
      tx = created();
      expect(tx.hasReceipt, isFalse);
      expect(repo.receipts, isEmpty);
      expect(await controller.loadReceipt(tx), isNull);
    });

    test('offline: transaksi tersimpan di perangkat dan ditandai', () async {
      final repo = FakeTransactionsRepository()
        ..offline = true
        ..items = [openingCash()];
      addTearDown(repo.dispose);
      final controller = TransactionsController(
        repo,
        companyId: 'c1',
        userId: 'test-user',
        role: CompanyRole.finance,
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(Duration.zero);

      expect(await controller.create('tx-1', _draft()), isTrue);
      expect(controller.notice, TransactionsController.offlineNotice);
      await Future<void>.delayed(Duration.zero);
      final tx = controller.transactions.singleWhere((t) => t.id == 'tx-1');
      expect(tx.isSyncing, isTrue);
      expect(controller.syncingCount, 1);
      // Edit/hapus ditunda sampai transaksi diterima server.
      expect(tx.canModify('test-user'), isFalse);

      // Retry dengan ID yang sama tidak menggandakan transaksi.
      expect(await controller.create('tx-1', _draft()), isTrue);
      expect(repo.items.where((t) => t.id == 'tx-1'), hasLength(1));
    });

    test('codec: transaksi lama tanpa field baru tetap terbaca', () {
      final values = TransactionCodec.draftValues(_draft(costCenterId: 'cc-1'));
      expect(values['costCenterId'], 'cc-1');
      expect(values['hasReceipt'], isFalse);

      final now = Timestamp.fromDate(DateTime.utc(2026, 3, 2));
      final old = TransactionCodec.fromDocument('lama', {
        'type': 'expense',
        'amount': 1000,
        'date': now,
        'description': 'Transaksi lama',
        'cashAccountId': '1100',
        'categoryAccountId': '5900',
        'status': 'approved',
        'createdBy': 'u1',
        'createdAt': now,
      });
      expect(old.costCenterId, isNull);
      expect(old.counterparty, isNull);
      expect(old.hasReceipt, isFalse);
    });
  });

  group('Pihak transaksi', () {
    TransactionDraft withParty(String? party) => TransactionDraft(
      type: TransactionType.expense,
      amount: 25000,
      date: DateTime.utc(2026, 3, 2),
      description: 'Belanja jajan rapat',
      cashAccountId: '1100',
      categoryAccountId: '5900',
      counterparty: party,
    );
    String? check(TransactionDraft d) => d.validate(
      accounts: defaultChartOfAccounts,
      bookkeepingStartDate: DateTime.utc(2026, 1, 1),
      now: DateTime.utc(2026, 3, 3),
    );

    test('opsional, dirapikan, dan dibatasi 100 karakter', () {
      expect(check(withParty(null)), isNull);
      expect(check(withParty('   ')), isNull);
      expect(withParty('   ').normalizedCounterparty, isNull);
      expect(
        withParty('  Indomaret Pintu Tiga USU ').normalizedCounterparty,
        'Indomaret Pintu Tiga USU',
      );
      expect(check(withParty('a' * 100)), isNull);
      expect(check(withParty('a' * 101)), isNotNull);
    });

    test('tersimpan lewat codec dan terbaca kembali', () async {
      final values = TransactionCodec.draftValues(
        withParty(' PT Maju Bersama '),
      );
      expect(values['counterparty'], 'PT Maju Bersama');
      expect(values['description'], 'Belanja jajan rapat');

      final repo = FakeTransactionsRepository();
      addTearDown(repo.dispose);
      await repo.create('c1', 'tx-1', withParty('PT Maju Bersama'));
      expect(repo.items.single.counterparty, 'PT Maju Bersama');
      expect(repo.items.single.toDraft().counterparty, 'PT Maju Bersama');
    });
  });

  group('Cost center', () {
    test('validasi nama', () {
      expect(validateCostCenterName(' A '), isNotNull);
      expect(validateCostCenterName('Pemasaran'), isNull);
      expect(validateCostCenterName('a' * 61), isNotNull);
      expect(validateCostCenterName('Baris\nbaru'), isNotNull);
    });

    test('draft membawa cost center ke transaksi', () async {
      final repo = FakeTransactionsRepository();
      addTearDown(repo.dispose);
      await repo.create('c1', 'tx-1', _draft(costCenterId: 'cc-9'));
      expect(repo.items.single.costCenterId, 'cc-9');
      expect(repo.items.single.toDraft().costCenterId, 'cc-9');
    });
  });

  test('Akun bawaan menyertakan E-wallet sebagai akun Kas/Bank', () {
    final wallet = defaultChartOfAccounts.firstWhere((a) => a.code == '1210');
    expect(wallet.name, 'E-wallet');
    expect(isCashBankAccount(wallet), isTrue);
  });

  test(
    'Pengingat jatuh tempo: terlambat, ≤ 7 hari, lunas & pending diabaikan',
    () {
      final today = DateTime.utc(2026, 3, 10);
      final snapshot = DashboardCalculator.build(
        accounts: defaultChartOfAccounts,
        transactions: [
          FinanceTransaction(
            id: 'pay',
            type: TransactionType.income,
            amount: 150000,
            date: DateTime.utc(2026, 3, 5),
            description: 'Pelunasan',
            cashAccountId: '1100',
            categoryAccountId: receivableAccountCode,
            receivableId: 'lunas',
            status: TransactionStatus.approved,
            createdBy: 'test-user',
            createdAt: DateTime.utc(2026, 3, 5),
          ),
        ],
        receivables: [
          sampleReceivable(
            id: 'telat',
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 9),
          ),
          sampleReceivable(
            id: 'hari-ini',
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 10),
          ),
          sampleReceivable(
            id: 'minggu-ini',
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 17),
          ),
          sampleReceivable(
            id: 'masih-lama',
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 18),
          ),
          sampleReceivable(
            id: 'lunas',
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 1),
          ),
          sampleReceivable(id: 'pending', dueDate: DateTime.utc(2026, 3, 1)),
        ],
        today: today,
      );
      expect(snapshot.receivableReminder.overdue, 1);
      expect(snapshot.receivableReminder.dueSoon, 2);
      expect(snapshot.payableReminder.isEmpty, isTrue);
    },
  );

  group('Notifikasi jatuh tempo', () {
    test('H-1 dan hari-H pukul 08.00; lewat, lunas, pending dilewati', () {
      final plan = DueReminderPlanner.plan(
        receivables: [
          sampleReceivable(
            id: 'lusa',
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 12),
          ),
          sampleReceivable(
            id: 'hari-ini',
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 10),
          ),
          sampleReceivable(id: 'pending', dueDate: DateTime.utc(2026, 3, 12)),
          sampleReceivable(
            id: 'lunas',
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 12),
          ),
        ],
        payables: [
          samplePayable(
            id: 'utang',
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 11),
          ),
        ],
        transactions: [
          FinanceTransaction(
            id: 'pay',
            type: TransactionType.income,
            amount: 150000,
            date: DateTime.utc(2026, 3, 5),
            description: 'Pelunasan',
            cashAccountId: '1100',
            categoryAccountId: receivableAccountCode,
            receivableId: 'lunas',
            status: TransactionStatus.approved,
            createdBy: 'test-user',
            createdAt: DateTime.utc(2026, 3, 5),
          ),
        ],
        // Sudah lewat jam 08.00 hari ini.
        now: DateTime(2026, 3, 10, 9),
      );

      expect(plan.map((r) => r.key), [
        'ap:utang:0', // utang hari-H dan H-1 (H-1 = hari ini, sudah lewat)
        'ar:lusa:1',
        'ar:lusa:0',
      ]);
      expect(plan.first.at, DateTime(2026, 3, 11, 8));
      expect(plan.first.title, 'Utang BILL-001 jatuh tempo hari ini');
      expect(plan[1].title, 'Piutang INV-001 jatuh tempo besok');
      expect(plan[1].body, contains('Customer Finova'));
    });

    test('dashboard menjadwalkan ulang saat data tagihan masuk', () async {
      final notifier = _RecordingNotifier();
      final receivables = FakeReceivablesRepository()
        ..items = [
          sampleReceivable(
            status: TransactionStatus.approved,
            dueDate: DateTime.utc(2026, 3, 20),
          ),
        ];
      final controller = DashboardController(
        ledgerRepository: FakeLedgerRepository(),
        chartRepository: FakeChartOfAccountsRepository()
          ..accounts = defaultChartOfAccounts,
        receivablesRepository: receivables,
        companyId: 'c1',
        reminders: notifier,
        clock: () => DateTime(2026, 3, 10, 9),
      );
      addTearDown(controller.dispose);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(notifier.synced, isNotEmpty);
      expect(notifier.synced.last.map((r) => r.key), ['ar:r1:1', 'ar:r1:0']);
    });
  });
}

class _RecordingNotifier implements ReminderNotifier {
  final synced = <List<PlannedReminder>>[];
  @override
  Future<void> sync(List<PlannedReminder> reminders) async =>
      synced.add(reminders);
  @override
  Future<void> clear() async {}
}
