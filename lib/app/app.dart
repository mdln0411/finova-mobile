import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/application/auth_controller.dart';
import '../features/company/application/company_controller.dart';
import '../features/company/data/firebase_company_repository.dart';
import '../features/company/domain/company.dart';
import '../features/company/domain/company_repository.dart';
import '../features/chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../features/transactions/data/firebase_transactions_repository.dart';
import '../features/transactions/domain/transactions_repository.dart';
import '../features/notifications/application/approval_updates_controller.dart';
import '../features/notifications/domain/approval_update.dart';
import '../features/ledger/domain/ledger_repository.dart';
import '../features/receivables/domain/receivables_repository.dart';
import '../features/payables/domain/payables_repository.dart';
import '../features/cost_centers/domain/cost_center.dart';
import '../features/onboarding/data/onboarding_store.dart';
import '../features/onboarding/presentation/onboarding_page.dart';
import '../core/notifications/due_reminders.dart';

import 'routes/app_router.dart';
import 'splash_gate.dart';
import 'theme/app_theme.dart';

// Widget akar aplikasi: menerima semua repository/controller dari luar (agar bisa diganti versi palsu saat test).
class FinovaApp extends StatefulWidget {
  const FinovaApp({
    super.key,
    required this.authController,
    this.companyRepository,
    this.chartRepository,
    this.transactionsRepository,
    this.ledgerRepository,
    this.receivablesRepository,
    this.payablesRepository,
    this.costCentersRepository,
    this.reminderNotifier,
    this.approvalAlerts,
    this.noticeStore,
    this.onboardingStore,
  });

  /// Penanda onboarding sudah dilihat; null = onboarding tidak ditampilkan
  /// (test lama tidak perlu melewatinya).
  final OnboardingStore? onboardingStore;
  final AuthController authController;
  final CompanyRepository? companyRepository;
  final ChartOfAccountsRepository? chartRepository;
  final TransactionsRepository? transactionsRepository;
  final LedgerRepository? ledgerRepository;
  final ReceivablesRepository? receivablesRepository;
  final PayablesRepository? payablesRepository;
  final CostCentersRepository? costCentersRepository;

  /// Notifikasi jatuh tempo; null di test agar plugin tidak dipanggil.
  final ReminderNotifier? reminderNotifier;

  /// Notifikasi persetujuan transaksi; null di test.
  final ApprovalAlerts? approvalAlerts;

  /// Penanda kabar dibaca; null = di memori saja.
  final NoticeStore? noticeStore;
  @override
  State<FinovaApp> createState() => _FinovaAppState();
}

// State yang membuat controller perusahaan, kabar persetujuan, dan router satu kali saja selama aplikasi hidup.
class _FinovaAppState extends State<FinovaApp> {
  late final CompanyController _company = CompanyController(
    widget.authController,
    widget.companyRepository ?? FirebaseCompanyRepository(),
  );
  late final TransactionsRepository _transactions =
      widget.transactionsRepository ?? FirebaseTransactionsRepository();
  late final ApprovalUpdatesController _approvalUpdates =
      ApprovalUpdatesController(
        repository: _transactions,
        store: widget.noticeStore,
        alerts: widget.approvalAlerts,
      );
  late final GoRouter _router = createAppRouter(
    auth: widget.authController,
    company: _company,
    chartRepository: widget.chartRepository,
    transactionsRepository: _transactions,
    approvalUpdates: _approvalUpdates,
    ledgerRepository: widget.ledgerRepository,
    receivablesRepository: widget.receivablesRepository,
    payablesRepository: widget.payablesRepository,
    costCentersRepository: widget.costCentersRepository,
    reminderNotifier: widget.reminderNotifier,
  );
  bool _signedIn = false;

  /// Onboarding tampil setiap aplikasi dibuka dalam keadaan belum login,
  /// sampai ditutup pada sesi ini. Tanpa store, onboarding dilewati.
  late bool _onboardingDone = widget.onboardingStore == null;

  // Saat widget dibuat: pasang listener perubahan login dan sambungkan kabar persetujuan.
  @override
  void initState() {
    super.initState();
    _signedIn = widget.authController.user != null;
    widget.authController.addListener(_onAuthChanged);
    _company.addListener(_bindApprovalUpdates);
    _bindApprovalUpdates();
  }

  /// Kabar persetujuan mengikuti pengguna dan perusahaan yang sedang aktif.
  void _bindApprovalUpdates() => _approvalUpdates.bind(
    companyId: _company.context?.company.id,
    userId: widget.authController.user?.uid,
    isManager: _company.context?.role == CompanyRole.manager,
  );

  /// Keluar akun: hapus pengingat agar tidak bocor ke pengguna berikutnya.
  void _onAuthChanged() {
    final signedIn = widget.authController.user != null;
    if (_signedIn && !signedIn) widget.reminderNotifier?.clear();
    _signedIn = signedIn;
    _bindApprovalUpdates();
  }

  // Bersihkan listener dan controller saat widget dihapus agar tidak terjadi memory leak.
  @override
  void dispose() {
    widget.authController.removeListener(_onAuthChanged);
    _company.removeListener(_bindApprovalUpdates);
    _router.dispose();
    _approvalUpdates.dispose();
    _company.dispose();
    super.dispose();
  }

  // Susunan tampilan: splash di paling atas, lalu MaterialApp.router (tema + GoRouter), onboarding menumpuk di atasnya.
  @override
  Widget build(BuildContext context) => SplashGate(
    auth: widget.authController,
    child: MaterialApp.router(
      title: 'Finova',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: _router,
      // Onboarding menumpuk di atas router agar halaman login di bawahnya
      // sudah siap saat onboarding ditutup.
      builder: (context, child) => ListenableBuilder(
        listenable: widget.authController,
        builder: (context, _) {
          final show =
              !_onboardingDone &&
              widget.authController.phase == AuthPhase.signedOut;
          return Stack(
            fit: StackFit.expand,
            children: [
              ?child,
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 380),
                child: show
                    ? OnboardingPage(
                        key: const ValueKey('onboarding'),
                        onDone: _finishOnboarding,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          );
        },
      ),
    ),
  );

  // Dipanggil saat onboarding ditutup: simpan penanda lalu sembunyikan onboarding.
  void _finishOnboarding() {
    setState(() => _onboardingDone = true);
    widget.onboardingStore?.markDone();
  }
}
