import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/app_shell.dart';
import '../../features/dashboard/presentation/dashboard_page.dart';
import '../../features/menu/presentation/menu_page.dart';
import '../../features/transactions/presentation/transactions_page.dart';
import '../../features/approvals/presentation/approvals_page.dart';
import '../../features/receivables/presentation/receivables_page.dart';
import '../../features/receivables/domain/receivables_repository.dart';
import '../../features/receivables/data/firebase_receivables_repository.dart';
import '../../features/payables/presentation/payables_page.dart';
import '../../features/payables/domain/payables_repository.dart';
import '../../features/payables/data/firebase_payables_repository.dart';
import '../../features/accounts/presentation/accounts_page.dart';
import '../../features/reports/presentation/reports_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/auth/application/auth_controller.dart';
import '../../features/auth/presentation/auth_page.dart';
import '../../features/auth/presentation/session_page.dart';
import '../../features/auth/presentation/complete_profile_page.dart';
import '../../features/company/application/company_controller.dart';
import '../../features/company/domain/company.dart';
import '../../features/company/presentation/company_onboarding_page.dart';
import '../../features/company/presentation/company_form_page.dart';
import '../../features/company/presentation/company_invitations_page.dart';
import '../../features/company/presentation/company_profile_page.dart';
import '../../features/chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../features/chart_of_accounts/data/firebase_chart_of_accounts_repository.dart';
import '../../features/chart_of_accounts/presentation/chart_of_accounts_page.dart';
import '../../features/transactions/domain/transactions_repository.dart';
import '../../features/transactions/data/firebase_transactions_repository.dart';
import '../../features/ledger/domain/ledger_repository.dart';
import '../../features/ledger/data/firebase_ledger_repository.dart';
import '../../features/ledger/presentation/ledger_page.dart';
import '../../core/notifications/due_reminders.dart';
import '../../features/notifications/application/approval_updates_controller.dart';
import '../../features/notifications/presentation/notifications_page.dart';
import '../../features/cost_centers/domain/cost_center.dart';
import '../../features/cost_centers/data/firebase_cost_centers_repository.dart';
import '../../features/cost_centers/presentation/cost_centers_page.dart';

// Membuat GoRouter: daftar semua halaman (route) dan aturan pengalihan halaman.
GoRouter createAppRouter({
  required AuthController auth,
  required CompanyController company,
  ChartOfAccountsRepository? chartRepository,
  TransactionsRepository? transactionsRepository,
  LedgerRepository? ledgerRepository,
  ReceivablesRepository? receivablesRepository,
  PayablesRepository? payablesRepository,
  CostCentersRepository? costCentersRepository,
  ReminderNotifier? reminderNotifier,
  ApprovalUpdatesController? approvalUpdates,
  String initialLocation = '/',
}) {
  // Pakai repository dari parameter (test) atau versi Firebase (aplikasi asli).
  final coaRepository = chartRepository ?? FirebaseChartOfAccountsRepository();
  final txRepository =
      transactionsRepository ?? FirebaseTransactionsRepository();
  final glRepository = ledgerRepository ?? FirebaseLedgerRepository();
  final arRepository = receivablesRepository ?? FirebaseReceivablesRepository();
  final apRepository = payablesRepository ?? FirebasePayablesRepository();
  final ccRepository = costCentersRepository ?? FirebaseCostCentersRepository();
  // Helper: halaman hanya dibangun jika data perusahaan aktif sudah tersedia.
  Widget companyScoped(Widget Function(CompanyContext current) builder) =>
      ListenableBuilder(
        listenable: company,
        builder: (context, _) {
          final current = company.context;
          if (current == null) return const SizedBox.shrink();
          return builder(current);
        },
      );
  return GoRouter(
    initialLocation: initialLocation,
    // refreshListenable: router menghitung ulang redirect setiap status login/perusahaan berubah.
    refreshListenable: Listenable.merge([auth, company]),
    // Redirect = penjaga halaman. Arahkan pengguna sesuai status login lalu status perusahaannya.
    redirect: (context, state) {
      final path = state.uri.path;
      final isAuthPage = [
        '/login',
        '/register',
        '/forgot-password',
      ].contains(path);
      // Tahap 1 (login): belum login -> /login, profil belum lengkap -> /complete-profile, sedang memuat/error -> /session.
      final authRedirect = switch (auth.phase) {
        AuthPhase.loading ||
        AuthPhase.profileError ||
        AuthPhase.sessionError => path == '/session' ? null : '/session',
        AuthPhase.signedOut => isAuthPage ? null : '/login',
        AuthPhase.profileIncomplete =>
          path == '/complete-profile' ? null : '/complete-profile',
        AuthPhase.signedIn => null,
      };
      if (auth.phase != AuthPhase.signedIn) return authRedirect;
      // Tahap 2 (perusahaan): belum punya perusahaan -> /company. Halaman undangan hanya untuk Manager.
      switch (company.phase) {
        case CompanyPhase.waiting:
        case CompanyPhase.loading:
        case CompanyPhase.error:
          return path == '/company' ? null : '/company';
        case CompanyPhase.noCompany:
          return ['/company', '/company/create', '/company/join'].contains(path)
              ? null
              : '/company';
        case CompanyPhase.active:
          if (path == '/company/invitations' &&
              company.context?.role != CompanyRole.manager) {
            return '/';
          }
          return isAuthPage ||
                  path == '/session' ||
                  path == '/complete-profile' ||
                  [
                    '/company',
                    '/company/create',
                    '/company/join',
                  ].contains(path)
              ? '/'
              : null;
      }
    },
    // Halaman cadangan jika URL tidak ditemukan.
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Halaman tidak ditemukan')),
      body: Center(
        child: FilledButton(
          onPressed: () => context.go('/'),
          child: const Text('Ke Beranda'),
        ),
      ),
    ),
    // Route di luar shell: onboarding perusahaan, profil, dan halaman login/daftar/lupa password (tanpa bottom navigation).
    routes: [
      GoRoute(
        path: '/company',
        builder: (context, state) => CompanyOnboardingPage(controller: company),
      ),
      GoRoute(
        path: '/company/create',
        builder: (context, state) => CompanyFormPage(controller: company),
      ),
      GoRoute(
        path: '/company/join',
        builder: (context, state) =>
            CompanyInvitationsPage(controller: company),
      ),
      GoRoute(
        path: '/company/invitations',
        builder: (context, state) =>
            CompanyInvitationsPage(controller: company, manage: true),
      ),
      GoRoute(
        path: '/complete-profile',
        builder: (context, state) => CompleteProfilePage(controller: auth),
      ),
      GoRoute(
        path: '/session',
        builder: (context, state) => SessionPage(controller: auth),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => AuthPage(
          key: const ValueKey('login'),
          controller: auth,
          mode: AuthPageMode.login,
        ),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => AuthPage(
          key: const ValueKey('register'),
          controller: auth,
          mode: AuthPageMode.register,
        ),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => AuthPage(
          key: const ValueKey('reset'),
          controller: auth,
          mode: AuthPageMode.reset,
        ),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.uri.path, child: child),
        // ShellRoute: semua halaman di dalamnya dibungkus AppShell (punya bottom navigation yang sama).
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => ListenableBuilder(
              listenable: Listenable.merge([auth, company]),
              builder: (context, _) {
                final current = company.context;
                if (current == null) return const SizedBox.shrink();
                return DashboardPage(
                  key: ValueKey(
                    'home:${current.company.id}:${current.role.name}',
                  ),
                  userName: auth.profile?.displayName,
                  company: current,
                  ledgerRepository: glRepository,
                  chartRepository: coaRepository,
                  receivablesRepository: arRepository,
                  payablesRepository: apRepository,
                  transactionsRepository: txRepository,
                  reminders: reminderNotifier,
                  approvalUpdates: approvalUpdates,
                );
              },
            ),
          ),
          GoRoute(
            path: '/transactions',
            builder: (context, state) => companyScoped(
              (current) => TransactionsPage(
                key: ValueKey('tx:${current.company.id}:${current.role.name}'),
                company: current,
                userId: auth.user?.uid,
                repository: txRepository,
                chartRepository: coaRepository,
                costCentersRepository: ccRepository,
              ),
            ),
          ),
          GoRoute(
            path: '/cost-centers',
            builder: (context, state) => companyScoped(
              (current) => CostCentersPage(
                key: ValueKey('cc:${current.company.id}:${current.role.name}'),
                company: current,
                repository: ccRepository,
              ),
            ),
          ),
          GoRoute(
            path: '/approvals',
            builder: (context, state) => companyScoped(
              (current) => ApprovalsPage(
                key: ValueKey('ap:${current.company.id}:${current.role.name}'),
                company: current,
                userId: auth.user?.uid,
                repository: txRepository,
                chartRepository: coaRepository,
                costCentersRepository: ccRepository,
              ),
            ),
          ),
          GoRoute(
            path: '/menu',
            builder: (context, state) => ListenableBuilder(
              listenable: company,
              builder: (context, _) => MenuPage(company: company.context),
            ),
          ),
          GoRoute(
            path: '/company/profile',
            builder: (context, state) => ListenableBuilder(
              listenable: company,
              builder: (context, _) {
                final current = company.context;
                if (current == null) return const SizedBox.shrink();
                return CompanyProfilePage(
                  key: ValueKey('profile:${current.company.id}'),
                  company: current,
                  controller: company,
                );
              },
            ),
          ),
          GoRoute(
            path: '/receivables',
            builder: (context, state) => companyScoped(
              (current) => ReceivablesPage(
                key: ValueKey('ar:${current.company.id}:${current.role.name}'),
                company: current,
                userId: auth.user?.uid,
                repository: arRepository,
                transactionsRepository: txRepository,
                chartRepository: coaRepository,
              ),
            ),
          ),
          GoRoute(
            path: '/payables',
            builder: (context, state) => companyScoped(
              (current) => PayablesPage(
                key: ValueKey('ap:${current.company.id}:${current.role.name}'),
                company: current,
                userId: auth.user?.uid,
                repository: apRepository,
                transactionsRepository: txRepository,
                chartRepository: coaRepository,
              ),
            ),
          ),
          GoRoute(
            path: '/ledger',
            builder: (context, state) => companyScoped(
              (current) => LedgerPage(
                key: ValueKey('gl:${current.company.id}'),
                company: current,
                repository: glRepository,
                chartRepository: coaRepository,
                receivablesRepository: arRepository,
                payablesRepository: apRepository,
              ),
            ),
          ),
          GoRoute(
            path: '/accounts',
            builder: (context, state) => companyScoped(
              (current) => AccountsPage(
                key: ValueKey(
                  'cash:${current.company.id}:${current.role.name}',
                ),
                company: current,
                repository: glRepository,
                chartRepository: coaRepository,
              ),
            ),
          ),
          GoRoute(
            path: '/categories',
            builder: (context, state) => ListenableBuilder(
              listenable: company,
              builder: (context, _) {
                final current = company.context;
                if (current == null) return const SizedBox.shrink();
                return ChartOfAccountsPage(
                  key: ValueKey('${current.company.id}:${current.role.name}'),
                  company: current,
                  repository: coaRepository,
                );
              },
            ),
          ),
          GoRoute(
            path: '/reports',
            builder: (context, state) => companyScoped(
              (current) => ReportsPage(
                key: ValueKey('rp:${current.company.id}'),
                company: current,
                ledgerRepository: glRepository,
                chartRepository: coaRepository,
                receivablesRepository: arRepository,
                payablesRepository: apRepository,
                costCentersRepository: ccRepository,
              ),
            ),
          ),
          GoRoute(
            path: '/notifications',
            builder: (context, state) => approvalUpdates == null
                ? const SizedBox.shrink()
                : NotificationsPage(controller: approvalUpdates),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => ListenableBuilder(
              listenable: company,
              builder: (context, _) {
                final current = company.context;
                if (current == null) return const SizedBox.shrink();
                return SettingsPage(
                  auth: auth,
                  company: current,
                  companyController: company,
                );
              },
            ),
          ),
        ],
      ),
    ],
  );
}
