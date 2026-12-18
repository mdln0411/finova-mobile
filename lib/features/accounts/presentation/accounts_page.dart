import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/finova_card.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/application/chart_of_accounts_controller.dart';
import '../../chart_of_accounts/domain/cash_bank_account.dart';
import '../../chart_of_accounts/domain/chart_account.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../../company/domain/company.dart';
import '../../ledger/application/ledger_controller.dart';
import '../../ledger/domain/ledger_calculator.dart';
import '../../ledger/domain/ledger_repository.dart';
import '../../../core/widgets/squircle_icon_badge.dart';

/// Saldo akun Kas & Bank dari transaksi yang sudah disetujui. Manager dapat
/// menambah rekening sendiri (mis. "Bank BCA", "Kas cabang").
class AccountsPage extends StatefulWidget {
  const AccountsPage({
    super.key,
    required this.company,
    required this.repository,
    required this.chartRepository,
  });
  final CompanyContext company;
  final LedgerRepository repository;
  final ChartOfAccountsRepository chartRepository;
  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

// State halaman Kas & Bank; mengambil data akun dan ledger dari controller.
class _AccountsPageState extends State<AccountsPage> {
  late final _ledger = LedgerController(
    widget.repository,
    companyId: widget.company.company.id,
  );
  late final _accounts = ChartOfAccountsController(
    widget.chartRepository,
    companyId: widget.company.company.id,
    canInitialize: false,
  );

  bool _busy = false;
  String? _error;
  String? _notice;

  // Hak akses di UI: hanya Manager yang melihat tombol tambah rekening.
  bool get _isManager => widget.company.role == CompanyRole.manager;

  @override
  void dispose() {
    _ledger.dispose();
    _accounts.dispose();
    super.dispose();
  }

  // Buka dialog tambah rekening, lalu simpan akun kas/bank baru jika diisi.
  Future<void> _add() async {
    final result = await showDialog<(CashBankKind, String)>(
      context: context,
      builder: (_) => const _AddCashBankDialog(),
    );
    if (result == null || !mounted) return;
    final (kind, name) = result;
    final code = nextCashBankCode(_accounts.accounts, kind);
    if (code == null) {
      setState(() {
        _notice = null;
        _error = 'Kode ${kind.label} sudah penuh (maksimal 99 rekening).';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.chartRepository.createAccount(
        widget.company.company.id,
        newCashBankAccount(code: code, name: name),
      );
      if (mounted) {
        setState(() => _notice = 'Rekening "$name" ($code) ditambahkan.');
      }
    } on ChartOfAccountsFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Rekening belum dapat ditambahkan. Coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Dibangun ulang setiap data ledger atau akun berubah.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_ledger, _accounts]),
    builder: (context, _) {
      // Saldo tiap akun kas/bank dihitung dari ledger (hanya transaksi yang disetujui), lalu dijumlahkan jadi total.
      final cashAccounts = cashBankAccounts(_accounts.accounts);
      final balances = _ledger.balancesFor(cashAccounts);
      final total = balances.values.fold(0, (sum, value) => sum + value);
      final error = _accounts.loadError ?? _ledger.loadError;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const PageHeader(
            title: 'Kas & Bank',
            subtitle:
                'Saldo dihitung dari transaksi yang sudah disetujui Manager.',
            icon: Icons.account_balance_wallet_rounded,
            color: AppColors.mint,
          ),
          const SizedBox(height: 20),
          if (_isManager &&
              !_accounts.loading &&
              _accounts.loadError == null) ...[
            FilledButton.icon(
              key: const ValueKey('cash-add'),
              onPressed: _busy ? null : _add,
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_rounded),
              label: const Text('Tambah rekening'),
            ),
            const SizedBox(height: 16),
          ],
          if (_error != null) AuthMessage(message: _error!),
          if (_notice != null) AuthMessage(message: _notice!, isError: false),
          // Urutan tampilan: loading -> error + tombol coba lagi -> kosong -> daftar akun.
          if (_ledger.loading || _accounts.loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (error != null) ...[
            AuthMessage(message: error),
            OutlinedButton.icon(
              onPressed: () {
                if (_accounts.loadError != null) _accounts.retry();
                if (_ledger.loadError != null) _ledger.retry();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ] else if (cashAccounts.isEmpty)
            const EmptyState(
              message:
                  'Akun Kas/Bank belum tersedia. Minta Manager menyiapkan '
                  'kategori akun atau menambah rekening.',
            )
          else ...[
            FadeSlideIn(child: _TotalCard(total: total)),
            const SizedBox(height: 16),
            for (final (i, account) in cashAccounts.indexed) ...[
              FadeSlideIn(
                delay: staggerDelay(i + 1),
                child: _CashAccountTile(
                  account: account,
                  balance: balances[account.code] ?? 0,
                  color: _tileColors[i % _tileColors.length],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ],
      );
    },
  );
}

// Dialog untuk memilih jenis (kas/bank) dan nama rekening baru.
class _AddCashBankDialog extends StatefulWidget {
  const _AddCashBankDialog();

  @override
  State<_AddCashBankDialog> createState() => _AddCashBankDialogState();
}

class _AddCashBankDialogState extends State<_AddCashBankDialog> {
  final _name = TextEditingController();
  var _kind = CashBankKind.bank;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  // Validasi nama tidak boleh kosong, lalu kembalikan hasil ke halaman.
  void _submit() {
    final name = _name.text.trim();
    if (name.length < 2 ||
        name.length > 100 ||
        name.contains(RegExp(r'[\r\n\t]'))) {
      setState(() => _error = 'Nama 2–100 karakter tanpa baris baru.');
      return;
    }
    Navigator.pop(context, (_kind, name));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tambah rekening'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<CashBankKind>(
          segments: [
            for (final kind in CashBankKind.values)
              ButtonSegment(value: kind, label: Text(kind.label)),
          ],
          selected: {_kind},
          showSelectedIcon: false,
          onSelectionChanged: (value) => setState(() => _kind = value.first),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('cash-name'),
          controller: _name,
          autofocus: true,
          maxLength: 100,
          decoration: InputDecoration(
            labelText: 'Nama rekening',
            hintText: _kind == CashBankKind.bank
                ? 'mis. Bank BCA 1234'
                : 'mis. Kas cabang Bandung',
            errorText: _error,
          ),
          onSubmitted: (_) => _submit(),
        ),
        const Text(
          'Rekening tidak dapat diubah atau dihapus setelah disimpan.',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        key: const ValueKey('cash-save'),
        onPressed: _submit,
        child: const Text('Simpan'),
      ),
    ],
  );
}

const _tileColors = [
  AppColors.mint,
  AppColors.primary,
  AppColors.purple,
  AppColors.orange,
  AppColors.sky,
];

// Kartu besar berisi total seluruh saldo kas & bank.
class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.total});
  final int total;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: AppColors.heroGradient,
      borderRadius: BorderRadius.circular(28),
      boxShadow: softShadow(),
    ),
    child: Stack(
      children: [
        Positioned(
          right: -30,
          top: -30,
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .12),
              shape: BoxShape.circle,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(22),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Total Kas & Bank',
                      style: TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatRupiah(total),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const FinovaMascot(size: 56, wave: false),
            ],
          ),
        ),
      ],
    ),
  );
}

// Kartu satu akun kas/bank beserta saldonya.
class _CashAccountTile extends StatelessWidget {
  const _CashAccountTile({
    required this.account,
    required this.balance,
    required this.color,
  });
  final ChartAccount account;
  final int balance;
  final Color color;

  @override
  Widget build(BuildContext context) => FinovaCard(
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        SquircleIconBadge(
          icon: Icons.account_balance_wallet_rounded,
          bgColor: color,
          size: 44,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                account.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              Text(
                account.isActive ? account.code : '${account.code} · Nonaktif',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Text(
                formatRupiah(balance),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: balance < 0 ? Colors.red.shade700 : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
