import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/application/auth_controller.dart';
import '../features/company/application/company_controller.dart';
import '../features/company/data/firebase_company_repository.dart';
import '../features/company/domain/company_repository.dart';
import '../features/chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../features/transactions/domain/transactions_repository.dart';
import '../features/ledger/domain/ledger_repository.dart';
import '../features/receivables/domain/receivables_repository.dart';
import '../features/payables/domain/payables_repository.dart';

import 'routes/app_router.dart';
import 'splash_gate.dart';
import 'theme/app_theme.dart';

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
  });
  final AuthController authController;
  final CompanyRepository? companyRepository;
  final ChartOfAccountsRepository? chartRepository;
  final TransactionsRepository? transactionsRepository;
  final LedgerRepository? ledgerRepository;
  final ReceivablesRepository? receivablesRepository;
  final PayablesRepository? payablesRepository;
  @override
  State<FinovaApp> createState() => _FinovaAppState();
}

class _FinovaAppState extends State<FinovaApp> {
  late final CompanyController _company = CompanyController(
    widget.authController,
    widget.companyRepository ?? FirebaseCompanyRepository(),
  );
  late final GoRouter _router = createAppRouter(
    auth: widget.authController,
    company: _company,
    chartRepository: widget.chartRepository,
    transactionsRepository: widget.transactionsRepository,
    ledgerRepository: widget.ledgerRepository,
    receivablesRepository: widget.receivablesRepository,
    payablesRepository: widget.payablesRepository,
  );
  @override
  void dispose() {
    _router.dispose();
    _company.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SplashGate(
    auth: widget.authController,
    child: MaterialApp.router(
      title: 'Finova',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: _router,
    ),
  );
}
