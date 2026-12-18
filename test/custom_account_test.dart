import 'package:finova/app/theme/app_theme.dart';
import 'package:finova/features/chart_of_accounts/application/chart_of_accounts_controller.dart';
import 'package:finova/features/chart_of_accounts/domain/chart_account.dart';
import 'package:finova/features/chart_of_accounts/domain/custom_account.dart';
import 'package:finova/features/chart_of_accounts/domain/default_chart_of_accounts.dart';
import 'package:finova/features/chart_of_accounts/presentation/chart_of_accounts_page.dart';
import 'package:finova/features/company/domain/company.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_auth_repository.dart';
import 'support/fake_chart_of_accounts_repository.dart';
import 'support/fake_company_repository.dart';

void main() {
  test('Saran kode memakai ratusan bebas dan melewati kode Kas & Bank', () {
    expect(
      suggestAccountCode(defaultChartOfAccounts, AccountType.revenue),
      '4300',
    );
    expect(
      suggestAccountCode(defaultChartOfAccounts, AccountType.expense),
      '5700',
    );
    expect(
      suggestAccountCode(defaultChartOfAccounts, AccountType.liability),
      '2300',
    );
    // 1100/1200 khusus Kas & Bank; 1300/1400 sudah dipakai.
    expect(
      suggestAccountCode(defaultChartOfAccounts, AccountType.asset),
      '1500',
    );
  });

  test('Validasi akun kustom', () {
    String? check(AccountType type, String code, String name) =>
        validateCustomAccount(
          newPostingAccount(type: type, code: code, name: name),
          defaultChartOfAccounts,
        );

    expect(check(AccountType.expense, '5700', 'Beban pemasaran'), isNull);
    expect(check(AccountType.equity, '3300', 'Prive'), isNull);
    expect(check(AccountType.expense, '4700', 'Salah awalan'), isNotNull);
    expect(check(AccountType.expense, '57', 'Kode pendek'), isNotNull);
    expect(check(AccountType.expense, '5000', 'Kode kelompok'), isNotNull);
    expect(
      check(AccountType.expense, '5200', 'Kode dipakai'),
      contains('dipakai'),
    );
    expect(
      check(AccountType.expense, '5700', 'beban GAJI'),
      contains('sudah ada'),
    );
    expect(check(AccountType.expense, '5700', 'x'), isNotNull);
    expect(
      check(AccountType.asset, '1150', 'Kas kecil'),
      contains('Kas & Bank'),
    );
    expect(
      validateCustomAccount(
        newPostingAccount(
          type: AccountType.expense,
          code: '5700',
          name: 'Iklan',
        ),
        const [],
      ),
      contains('kategori default'),
    );
  });

  test('Finance tidak dapat menambah akun; Manager dapat', () async {
    final repo = FakeChartOfAccountsRepository()
      ..accounts = defaultChartOfAccounts;
    final finance = ChartOfAccountsController(
      repo,
      companyId: 'company-1',
      canInitialize: false,
    );
    final manager = ChartOfAccountsController(
      repo,
      companyId: 'company-1',
      canInitialize: true,
    );
    addTearDown(() async {
      finance.dispose();
      manager.dispose();
      await repo.dispose();
    });
    await flushAuth();
    expect(
      await finance.createAccount(
        type: AccountType.expense,
        code: '5700',
        name: 'Beban pemasaran',
      ),
      isFalse,
    );
    expect(repo.created, isEmpty);
    expect(
      await manager.createAccount(
        type: AccountType.expense,
        code: '5700',
        name: 'Beban pemasaran',
      ),
      isTrue,
    );
    expect(repo.created.single.parentCode, '5000');
    expect(repo.created.single.normalBalance, BalanceSide.debit);
    expect(manager.notice, contains('5700'));
    // Kode yang sama ditolak sebelum menulis ke repository.
    expect(
      await manager.createAccount(
        type: AccountType.expense,
        code: '5700',
        name: 'Beban iklan',
      ),
      isFalse,
    );
    expect(manager.actionError, contains('dipakai'));
    expect(repo.created, hasLength(1));
  });

  testWidgets('Manager menambah akun manual lewat dialog', (tester) async {
    final repo = FakeChartOfAccountsRepository()
      ..accounts = defaultChartOfAccounts;
    addTearDown(repo.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ChartOfAccountsPage(company: testCompany, repository: repo),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final add = find.byKey(const ValueKey('coa-add'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();

    // Default kelompok Beban dengan kode saran 5700.
    expect(find.widgetWithText(TextField, '5700'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('coa-save')));
    await tester.pumpAndSettle();
    expect(repo.created, isEmpty, reason: 'nama kosong ditolak');

    await tester.enterText(
      find.byKey(const ValueKey('coa-name')),
      'Beban pemasaran',
    );
    await tester.tap(find.byKey(const ValueKey('coa-save')));
    await tester.pumpAndSettle();
    expect(repo.created.single.code, '5700');
    expect(repo.created.single.name, 'Beban pemasaran');
    expect(find.text('Akun ditambahkan'), findsOneWidget);
    expect(find.textContaining('5700 · Beban pemasaran'), findsWidgets);
  });

  testWidgets('Finance tidak melihat tombol tambah akun', (tester) async {
    final repo = FakeChartOfAccountsRepository()
      ..accounts = defaultChartOfAccounts;
    addTearDown(repo.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChartOfAccountsPage(
            company: CompanyContext(
              company: testCompany.company,
              role: CompanyRole.finance,
            ),
            repository: repo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('coa-add')), findsNothing);
  });
}
