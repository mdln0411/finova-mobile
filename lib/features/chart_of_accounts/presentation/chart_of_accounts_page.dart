import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/filter_pills.dart';
import '../../../core/widgets/finova_card.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/status_toast.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../company/domain/company.dart';
import '../application/chart_of_accounts_controller.dart';
import '../domain/chart_account.dart';
import '../domain/chart_of_accounts_repository.dart';
import '../domain/custom_account.dart';
import '../../../core/widgets/squircle_icon_badge.dart';

// Halaman Kategori / Bagan Akun (Chart of Accounts): daftar akun pemasukan, pengeluaran, aset, dll.
class ChartOfAccountsPage extends StatefulWidget {
  const ChartOfAccountsPage({
    super.key,
    required this.company,
    required this.repository,
  });
  final CompanyContext company;
  final ChartOfAccountsRepository repository;
  @override
  State<ChartOfAccountsPage> createState() => _ChartOfAccountsPageState();
}

// State halaman kategori; data dan aksi diambil dari ChartOfAccountsController.
class _ChartOfAccountsPageState extends State<ChartOfAccountsPage> {
  late final _controller = ChartOfAccountsController(
    widget.repository,
    companyId: widget.company.company.id,
    canInitialize: widget.company.role == CompanyRole.manager,
  );
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // Buka dialog tambah akun, lalu simpan akun baru lewat controller dan tampilkan toast hasilnya.
  Future<void> _addAccount() async {
    final result = await showDialog<(AccountType, String, String)>(
      context: context,
      builder: (_) => _AddAccountDialog(
        accounts: _controller.accounts,
        initialType: _controller.filter ?? AccountType.expense,
      ),
    );
    if (result == null || !mounted) return;
    final (type, code, name) = result;
    final ok = await _controller.createAccount(
      type: type,
      code: code,
      name: name,
    );
    if (!mounted) return;
    // Toast agar hasil terlihat walau pesan di atas daftar sedang tergulir.
    showStatusToast(
      context,
      success: ok,
      title: ok ? 'Akun ditambahkan' : 'Akun belum tersimpan',
      message: ok
          ? '$code · $name (${type.label})'
          : _controller.actionError ?? 'Silakan coba lagi.',
    );
  }

  // Tampilan dibangun ulang saat data akun berubah: loading, error, atau daftar akun per jenis.
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final controller = _controller;
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          PageHeader(
            title: 'Kategori Akun',
            subtitle:
                '${widget.company.company.name} · ${widget.company.role.label}',
            icon: Icons.account_tree_rounded,
            color: AppColors.orange,
          ),
          const SizedBox(height: 16),
          const FadeSlideIn(
            delay: Duration(milliseconds: 80),
            child: FinovaCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SquircleIconBadge(
                    icon: Icons.lightbulb_rounded,
                    bgColor: AppColors.yellow,
                    size: 44,
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Fondasi pembukuan bisnis',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Pendapatan dan beban dipisahkan dari aset, liabilitas, dan ekuitas. '
                          'Pinjaman, modal, serta transfer bukan otomatis pendapatan atau beban.',
                          style: TextStyle(
                            color: AppColors.muted,
                            height: 1.6,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilterPills<AccountType?>(
            selected: controller.filter,
            onSelected: controller.setFilter,
            options: [
              const FilterOption(null, 'Semua'),
              for (final type in AccountType.values)
                FilterOption(type, type.label),
            ],
          ),
          const SizedBox(height: 20),
          if (controller.loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (controller.loadError != null) ...[
            AuthMessage(message: controller.loadError!),
            OutlinedButton.icon(
              onPressed: controller.busy ? null : controller.retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ] else ...[
            if (controller.actionError != null)
              AuthMessage(message: controller.actionError!),
            if (controller.notice != null)
              AuthMessage(message: controller.notice!, isError: false),
            if (controller.canInitialize) ...[
              FilledButton.icon(
                onPressed: controller.busy
                    ? null
                    : controller.initializeDefaults,
                icon: controller.busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.playlist_add_rounded),
                label: Text(
                  controller.busy
                      ? 'Menyiapkan kategori…'
                      : 'Siapkan kategori default',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Akun yang sudah ada tidak diubah. Tombol ini juga dapat melengkapi akun default yang belum tersedia.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.muted,
                  height: 1.6,
                ),
              ),
              if (controller.accounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const ValueKey('coa-add'),
                  onPressed: controller.busy ? null : _addAccount,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Tambah akun manual'),
                ),
              ],
              const SizedBox(height: 20),
            ],
            if (controller.accounts.isEmpty)
              EmptyState(
                message: (controller.canInitialize
                    ? 'Belum ada kategori akun. Siapkan daftar default untuk perusahaan Anda.'
                    : 'Belum ada kategori akun. Minta Manager menyiapkan daftar default.'),
              )
            else if (controller.visibleAccounts.isEmpty)
              const EmptyState(message: 'Belum ada akun pada kelompok ini.')
            else ...[
              Text(
                '${controller.visibleAccounts.length} akun · Saldo normal debit/kredit',
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              for (final (i, account)
                  in controller.visibleAccounts.indexed) ...[
                FadeSlideIn(
                  key: ValueKey(account.code),
                  delay: staggerDelay(i),
                  child: _AccountCard(account: account),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ],
          const SizedBox(height: 20),
          const Text(
            'Kelompok akun tidak dapat dipakai untuk posting. '
            'Pencatatan transaksi dan jurnal berpasangan belum tersedia.',
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.6),
          ),
        ],
      );
    },
  );
}

// Dialog tambah akun: pilih jenis akun, isi kode dan nama.
class _AddAccountDialog extends StatefulWidget {
  const _AddAccountDialog({required this.accounts, required this.initialType});
  final List<ChartAccount> accounts;
  final AccountType initialType;

  @override
  State<_AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends State<_AddAccountDialog> {
  late var _type = widget.initialType;
  late final _code = TextEditingController(
    text: suggestAccountCode(widget.accounts, _type) ?? '',
  );
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  // Saat jenis akun diganti, kode akun ikut disesuaikan.
  void _setType(AccountType? type) {
    if (type == null || type == _type) return;
    setState(() {
      _type = type;
      _code.text = suggestAccountCode(widget.accounts, type) ?? '';
      _error = null;
    });
  }

  // Validasi isian lalu kembalikan (jenis, kode, nama) ke halaman.
  void _submit() {
    final account = newPostingAccount(
      type: _type,
      code: _code.text,
      name: _name.text,
    );
    final error = validateCustomAccount(account, widget.accounts);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, (_type, account.code, account.name));
  }

  // Teks penjelasan kegunaan tiap jenis akun di dalam dialog.
  String get _usage => switch (_type) {
    AccountType.revenue => 'Akan muncul sebagai kategori Pemasukan.',
    AccountType.expense => 'Akan muncul sebagai kategori Pengeluaran.',
    _ =>
      'Tampil di daftar akun dan Neraca; belum dapat dipilih pada '
          'form transaksi.',
  };

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tambah akun'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<AccountType>(
          key: const ValueKey('coa-type'),
          initialValue: _type,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Kelompok akun'),
          items: [
            for (final type in AccountType.values)
              DropdownMenuItem(
                value: type,
                child: Text('${type.groupCode} · ${type.label}'),
              ),
          ],
          onChanged: _setType,
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('coa-code'),
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 4,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'Kode akun',
            helperText:
                'Awalan ${_type.codePrefix} · saldo normal '
                '${_type.normalBalance.label}',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('coa-name'),
          controller: _name,
          autofocus: true,
          maxLength: 100,
          decoration: InputDecoration(
            labelText: 'Nama akun',
            hintText: 'mis. Beban pemasaran',
            errorText: _error,
            errorMaxLines: 3,
          ),
          onSubmitted: (_) => _submit(),
        ),
        Text(
          '$_usage Akun tidak dapat diubah atau dihapus setelah disimpan.',
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 12,
            height: 1.5,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        key: const ValueKey('coa-save'),
        onPressed: _submit,
        child: const Text('Simpan'),
      ),
    ],
  );
}

// Warna khas per jenis akun agar mudah dibedakan.
Color accountTypeColor(AccountType type) => switch (type) {
  AccountType.asset => AppColors.mint,
  AccountType.liability => AppColors.pink,
  AccountType.equity => AppColors.purple,
  AccountType.revenue => AppColors.primary,
  AccountType.expense => AppColors.orange,
};

// Kartu satu akun: kode, nama, dan jenisnya.
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account});
  final ChartAccount account;
  @override
  Widget build(BuildContext context) {
    final color = accountTypeColor(account.type);
    return FinovaCard(
      color: account.isPosting ? Colors.white : AppColors.surface,
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 64,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.code,
                  style: TextStyle(color: color, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  account.name,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.soft(color, .16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        account.type.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color.lerp(color, AppColors.text, .35),
                        ),
                      ),
                    ),
                    Text(
                      'Normal ${account.normalBalance.label}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    Text(
                      account.isPosting ? 'Akun posting' : 'Kelompok',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                    if (!account.isActive)
                      const Text(
                        'Nonaktif',
                        style: TextStyle(color: AppColors.muted),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
