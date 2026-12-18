import 'package:finova/app/theme/app_theme.dart';
import 'package:finova/features/chart_of_accounts/domain/default_chart_of_accounts.dart';
import 'package:finova/features/company/domain/company.dart';
import 'package:finova/features/dashboard/presentation/dashboard_page.dart';
import 'package:finova/features/notifications/application/approval_updates_controller.dart';
import 'package:finova/features/notifications/domain/approval_update.dart';
import 'package:finova/features/notifications/presentation/notifications_page.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_chart_of_accounts_repository.dart';
import 'support/fake_company_repository.dart';
import 'support/fake_ledger_repository.dart';
import 'support/fake_receivables_repository.dart';
import 'support/fake_transactions_repository.dart';

class _RecordingAlerts implements ApprovalAlerts {
  final shown = <ApprovalUpdate>[];
  @override
  Future<void> show(ApprovalUpdate update) async => shown.add(update);
}

/// Transaksi yang sudah diputuskan Manager pada [at].
FinanceTransaction decided(
  String id, {
  required DateTime at,
  String createdBy = 'finance-1',
  String approvedBy = 'manager-1',
  bool approved = true,
  String? reason,
}) {
  final base = sampleTransaction(id: id, createdBy: createdBy);
  return FinanceTransaction(
    id: base.id,
    type: base.type,
    amount: base.amount,
    date: base.date,
    description: base.description,
    cashAccountId: base.cashAccountId,
    categoryAccountId: base.categoryAccountId,
    status: approved ? TransactionStatus.approved : TransactionStatus.rejected,
    createdBy: base.createdBy,
    createdAt: base.createdAt,
    approvedBy: approvedBy,
    approvedAt: at,
    rejectReason: reason,
  );
}

void main() {
  final t0 = DateTime.utc(2026, 12, 1, 9);

  group('ApprovalUpdate.forUser', () {
    test('hanya keputusan atas transaksi milik pengguna, terbaru dulu', () {
      final updates = ApprovalUpdate.forUser([
        sampleTransaction(id: 'pending', createdBy: 'finance-1'),
        decided('lama', at: t0),
        decided('baru', at: t0.add(const Duration(hours: 1))),
        decided('orang-lain', at: t0, createdBy: 'finance-2'),
        // Manager yang mencatat lalu menyetujui sendiri tidak dikabari.
        decided(
          'sendiri',
          at: t0,
          createdBy: 'finance-1',
          approvedBy: 'finance-1',
        ),
      ], 'finance-1');
      expect(updates.map((u) => u.id), ['baru', 'lama']);
    });

    test('Manager: transaksi anggota lain yang menunggu ikut dikabarkan', () {
      final items = [
        sampleTransaction(id: 'dari-finance', createdBy: 'finance-1'),
        sampleTransaction(id: 'milik-sendiri', createdBy: 'manager-1'),
        decided('sudah-diputus', at: t0),
      ];
      final manager = ApprovalUpdate.forUser(
        items,
        'manager-1',
        isManager: true,
      );
      expect(manager.map((u) => u.id), ['dari-finance']);
      expect(manager.single.title, 'Transaksi baru perlu persetujuan');
      expect(manager.single.body, endsWith('menunggu persetujuan Anda.'));
      // Tanpa peran Manager, transaksi menunggu tidak dikabarkan.
      expect(ApprovalUpdate.forUser(items, 'manager-1'), isEmpty);
    });

    test('isi kabar disetujui dan ditolak', () {
      final ok = ApprovalUpdate(decided('a', at: t0));
      expect(ok.title, 'Transaksi disetujui');
      expect(ok.body, contains('Rp'));
      expect(ok.body, contains('Beli ATK kantor'));
      final no = ApprovalUpdate(
        decided('b', at: t0, approved: false, reason: 'Nota buram'),
      );
      expect(no.title, 'Transaksi ditolak');
      expect(no.body, endsWith('Alasan: Nota buram'));
    });
  });

  group('ApprovalUpdatesController', () {
    late FakeTransactionsRepository repo;
    late _RecordingAlerts alerts;
    late MemoryNoticeStore store;

    setUp(() {
      // Fake menyetujui atas nama uid ini, dengan approvedAt = sekarang.
      repo = FakeTransactionsRepository(uid: 'manager-1');
      alerts = _RecordingAlerts();
      store = MemoryNoticeStore();
    });
    tearDown(() => repo.dispose());

    ApprovalUpdatesController create() {
      final c = ApprovalUpdatesController(
        repository: repo,
        store: store,
        alerts: alerts,
        // Jam perangkat sebelum keputusan apa pun di test.
        clock: () => t0,
      );
      addTearDown(c.dispose);
      return c;
    }

    test('Manager dinotifikasi saat anggota mengajukan transaksi', () async {
      final finance = FakeTransactionsRepository(uid: 'finance-1');
      addTearDown(finance.dispose);
      final c = ApprovalUpdatesController(
        repository: finance,
        store: store,
        alerts: alerts,
        clock: () => t0,
      )..bind(companyId: 'c', userId: 'manager-1', isManager: true);
      addTearDown(c.dispose);
      await pumpEventQueue();

      final draft = TransactionDraft(
        type: TransactionType.expense,
        amount: 75000,
        date: DateTime.utc(2026, 12, 2),
        description: 'Bensin operasional',
        cashAccountId: '1100',
        categoryAccountId: '5500',
      );
      await finance.create('c', 'baru', draft);
      await pumpEventQueue();
      expect(alerts.shown.map((u) => u.title), [
        'Transaksi baru perlu persetujuan',
      ]);
      expect(c.unreadCount, 1);

      // Setelah diputuskan, kabar menunggu hilang dari kotak masuk.
      await finance.approve('c', 'baru');
      await pumpEventQueue();
      expect(c.updates, isEmpty);
    });

    test('dua keputusan pada waktu yang sama tetap dikabarkan', () async {
      final c = create()..bind(companyId: 'c', userId: 'finance-1');
      await pumpEventQueue();
      final t1 = t0.add(const Duration(minutes: 5));
      repo.events.add([decided('a', at: t1)]);
      await pumpEventQueue();
      repo.events.add([decided('a', at: t1), decided('b', at: t1)]);
      await pumpEventQueue();
      expect(alerts.shown.map((u) => u.id), ['a', 'b']);
      expect(c.updates, hasLength(2));
    });

    test('pertama dipasang: keputusan lama tidak dikabarkan ulang', () async {
      repo.items = [decided('lama', at: t0.subtract(const Duration(days: 1)))];
      final c = create()..bind(companyId: 'c', userId: 'finance-1');
      await pumpEventQueue();
      expect(c.updates, hasLength(1));
      expect(c.unreadCount, 0);
      expect(alerts.shown, isEmpty);
    });

    test('keputusan baru: notifikasi, belum dibaca, lalu ditandai', () async {
      repo.items = [
        sampleTransaction(id: 'a', createdBy: 'finance-1'),
        sampleTransaction(id: 'b', createdBy: 'finance-1'),
      ];
      final c = create()..bind(companyId: 'c', userId: 'finance-1');
      await pumpEventQueue();
      expect(c.updates, isEmpty);

      await repo.approve('c', 'a');
      await repo.reject('c', 'b', 'Nota buram');
      await pumpEventQueue();
      expect(alerts.shown.map((u) => u.id), unorderedEquals(['a', 'b']));
      expect(c.unreadCount, 2);

      await c.markAllRead();
      expect(c.unreadCount, 0);

      // Pemasangan ulang (aplikasi dibuka lagi) tidak mengulang notifikasi.
      alerts.shown.clear();
      final again = create()..bind(companyId: 'c', userId: 'finance-1');
      await pumpEventQueue();
      expect(again.updates, hasLength(2));
      expect(again.unreadCount, 0);
      expect(alerts.shown, isEmpty);
    });

    test('keputusan saat aplikasi tertutup dikabarkan saat dibuka', () async {
      await store.write('approval_read:finance-1:c', t0);
      await store.write('approval_alerted:finance-1:c', t0);
      repo.items = [decided('x', at: t0.add(const Duration(hours: 2)))];
      final c = create()..bind(companyId: 'c', userId: 'finance-1');
      await pumpEventQueue();
      expect(alerts.shown.map((u) => u.id), ['x']);
      expect(c.unreadCount, 1);
    });

    test('hapus kabar: hilang, tetap terhapus setelah dibuka lagi', () async {
      await store.write('approval_read:finance-1:c', t0);
      await store.write('approval_alerted:finance-1:c', t0);
      repo.items = [
        decided('x', at: t0.add(const Duration(hours: 2))),
        decided('y', at: t0.add(const Duration(hours: 1)), approved: false),
      ];
      final c = create()..bind(companyId: 'c', userId: 'finance-1');
      await pumpEventQueue();
      expect(c.unreadCount, 2);

      await c.dismiss(c.updates.first);
      expect(c.updates.map((u) => u.id), ['y']);
      expect(c.unreadCount, 1, reason: 'kabar terhapus tidak dihitung');
      // Transaksinya tidak ikut berubah.
      expect(repo.items.map((t) => t.id), containsAll(['x', 'y']));

      final again = create()..bind(companyId: 'c', userId: 'finance-1');
      await pumpEventQueue();
      expect(again.updates.map((u) => u.id), ['y']);

      // Pengguna lain di perangkat yang sama tidak terpengaruh.
      final other = create()..bind(companyId: 'c', userId: 'finance-2');
      await pumpEventQueue();
      expect(other.updates, isEmpty);
    });

    test('kabar baru atas transaksi yang sama tetap muncul', () {
      final pending = ApprovalUpdate(
        sampleTransaction(id: 'p', createdBy: 'finance-1'),
      );
      final approved = ApprovalUpdate(
        decided('p', at: t0.add(const Duration(hours: 3))),
      );
      expect(pending.id, approved.id);
      expect(pending.noticeKey, isNot(approved.noticeKey));
    });

    test('keluar akun atau pindah perusahaan mengosongkan kabar', () async {
      await store.write('approval_read:finance-1:c', t0);
      await store.write('approval_alerted:finance-1:c', t0);
      repo.items = [decided('x', at: t0.add(const Duration(hours: 2)))];
      final c = create()..bind(companyId: 'c', userId: 'finance-1');
      await pumpEventQueue();
      expect(c.updates, hasLength(1));
      c.bind(companyId: null, userId: null);
      expect(c.updates, isEmpty);
      expect(c.unreadCount, 0);
    });

    test('galat memuat transaksi tidak membuat crash', () async {
      repo.readFailure = const TransactionFailure('gagal');
      final c = create()..bind(companyId: 'c', userId: 'finance-1');
      await pumpEventQueue();
      expect(c.updates, isEmpty);
    });
  });

  group('Tampilan notifikasi', () {
    late FakeTransactionsRepository repo;
    late ApprovalUpdatesController controller;

    Future<void> seed() async {
      repo = FakeTransactionsRepository(uid: 'manager-1')
        ..items = [
          decided('ok', at: t0.add(const Duration(hours: 1))),
          decided(
            'no',
            at: t0.add(const Duration(hours: 2)),
            approved: false,
            reason: 'Nota buram',
          ),
        ];
      addTearDown(repo.dispose);
      final store = MemoryNoticeStore();
      await store.write('approval_read:finance-1:c', t0);
      await store.write('approval_alerted:finance-1:c', t0);
      controller = ApprovalUpdatesController(repository: repo, store: store)
        ..bind(companyId: 'c', userId: 'finance-1');
      addTearDown(controller.dispose);
    }

    testWidgets('lonceng beranda menampilkan jumlah belum dibaca', (
      tester,
    ) async {
      await tester.runAsync(seed);
      await tester.runAsync(pumpEventQueue);
      final ledger = FakeLedgerRepository();
      final receivables = FakeReceivablesRepository();
      addTearDown(ledger.dispose);
      addTearDown(receivables.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: DashboardPage(
              company: CompanyContext(
                company: testCompany.company,
                role: CompanyRole.finance,
              ),
              ledgerRepository: ledger,
              chartRepository: FakeChartOfAccountsRepository()
                ..accounts = defaultChartOfAccounts,
              receivablesRepository: receivables,
              approvalUpdates: controller,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('notification-bell')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('notification-badge')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('kotak masuk: isi kabar, penanda baru, lalu dibaca', (
      tester,
    ) async {
      await tester.runAsync(seed);
      await tester.runAsync(pumpEventQueue);
      expect(controller.unreadCount, 2);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: NotificationsPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Transaksi disetujui'), findsOneWidget);
      expect(find.text('Transaksi ditolak'), findsOneWidget);
      expect(find.text('Alasan: Nota buram'), findsOneWidget);
      // Penanda "baru" tetap terlihat selama halaman terbuka.
      expect(find.byKey(const ValueKey('notice-new-ok')), findsOneWidget);
      expect(find.byKey(const ValueKey('notice-new-no')), findsOneWidget);
      expect(controller.unreadCount, 0);
    });

    testWidgets('kotak masuk: geser untuk menghapus kabar', (tester) async {
      await tester.runAsync(seed);
      await tester.runAsync(pumpEventQueue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: NotificationsPage(controller: controller),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Geser notifikasi'), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('notice-ok')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      expect(find.text('Transaksi disetujui'), findsNothing);
      expect(find.text('Transaksi ditolak'), findsOneWidget);
      expect(controller.updates.map((u) => u.id), ['no']);
    });

    testWidgets('kotak masuk kosong', (tester) async {
      final repo = FakeTransactionsRepository();
      addTearDown(repo.dispose);
      final c = ApprovalUpdatesController(repository: repo);
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(home: NotificationsPage(controller: c)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Belum ada kabar persetujuan.'), findsOneWidget);
    });
  });
}
