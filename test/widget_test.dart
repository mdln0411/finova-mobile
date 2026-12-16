import 'support/fake_company_repository.dart';
import 'support/fake_auth_repository.dart';
import 'support/fake_chart_of_accounts_repository.dart';
import 'support/fake_ledger_repository.dart';
import 'support/fake_receivables_repository.dart';

import 'package:finova/app/routes/app_destinations.dart';
import 'package:finova/app/routes/app_router.dart';
import 'package:finova/app/theme/app_theme.dart';
import 'package:finova/core/utils/rupiah.dart';
import 'package:finova/features/menu/presentation/menu_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Format Rupiah mempertahankan integer, nol, dan nilai negatif', () {
    expect(formatRupiah(48750000), 'Rp 48.750.000');
    expect(formatRupiah(0), 'Rp 0');
    expect(formatRupiah(-1250000), '-Rp 1.250.000');
  });

  testWidgets(
    'Dashboard menampilkan perusahaan dan empty state tanpa angka dummy',
    (tester) async {
      await tester.pumpWidget(await authenticatedApp());
      await tester.pumpAndSettle();
      expect(find.text('finova'), findsOneWidget);
      expect(find.text('CV Finova Sejahtera'), findsOneWidget);
      expect(find.text('Manager · Anggota aktif'), findsOneWidget);
      expect(find.text('Rp 48.750.000'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Transaksi terbaru'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Belum ada transaksi yang disetujui.'), findsOneWidget);
      expect(find.text('Pembayaran proyek website'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Tab utama dan seluruh modul menu dapat dibuka', (tester) async {
    await tester.pumpWidget(await authenticatedApp());
    await tester.pumpAndSettle();
    for (final (label, content) in [
      ('Transaksi', 'Belum ada transaksi.'),
      ('Persetujuan', 'Tidak ada transaksi yang menunggu persetujuan.'),
    ]) {
      await tester.tap(find.widgetWithText(NavigationDestination, label));
      await tester.pumpAndSettle();
      expect(find.text(content), findsOneWidget);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Beranda'));
      await tester.pumpAndSettle();
      expect(find.text('finova'), findsOneWidget);
    }
    for (final destination in AppDestination.values) {
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      final target = find.byKey(ValueKey('menu-${destination.name}'));
      await tester.scrollUntilVisible(
        target,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(target);
      await tester.pumpAndSettle();
      if (destination == AppDestination.settings) {
        // Tombol keluar ada di bagian bawah halaman Pengaturan.
        await tester.scrollUntilVisible(
          find.text('Keluar dari akun'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
      }
      expect(
        find.text(
          destination == AppDestination.dashboard
              ? 'finova'
              : destination == AppDestination.settings
              ? 'Keluar dari akun'
              : destination == AppDestination.categories
              ? 'Kategori Akun'
              : destination == AppDestination.transactions
              ? 'Belum ada transaksi.'
              : destination == AppDestination.approvals
              ? 'Tidak ada transaksi yang menunggu persetujuan.'
              : destination == AppDestination.ledger
              ? 'Kategori akun belum tersedia. Minta Manager menyiapkannya.'
              : destination == AppDestination.accounts
              ? 'Akun Kas/Bank belum tersedia. Minta Manager menyiapkan kategori akun atau menambah rekening.'
              : destination == AppDestination.receivables
              ? 'Piutang'
              : destination == AppDestination.payables
              ? 'Utang'
              : destination == AppDestination.reports
              ? 'Export PDF'
              : destination == AppDestination.costCenters
              ? 'Belum ada cost center.'
              : 'Ruang untuk langkah berikutnya',
        ),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(MenuPage), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Deep link dan rute tidak dikenal dapat dipulihkan', (
    tester,
  ) async {
    final auth = await readyAuth();
    final receivables = FakeReceivablesRepository();
    addTearDown(receivables.dispose);
    final router = createAppRouter(
      auth: auth,
      company: await readyCompany(auth),
      chartRepository: FakeChartOfAccountsRepository(),
      ledgerRepository: FakeLedgerRepository(),
      receivablesRepository: receivables,
      initialLocation: '/reports',
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    );
    await tester.pumpAndSettle();
    expect(find.text('Laporan'), findsOneWidget);
    router.go('/unknown');
    await tester.pumpAndSettle();
    expect(find.text('Halaman tidak ditemukan'), findsOneWidget);
    await tester.tap(find.text('Ke Beranda'));
    await tester.pumpAndSettle();
    expect(find.text('finova'), findsOneWidget);
  });

  for (final scale in [1.0, 1.6, 2.0]) {
    testWidgets('Dashboard layar 320dp, skala teks $scale, tanpa overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(await authenticatedApp());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 12; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -350));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}
