import '../../../core/notifications/due_reminders.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/finova_card.dart';
import '../../../core/widgets/motion.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/domain/chart_of_accounts_repository.dart';
import '../application/dashboard_controller.dart';
import '../../company/domain/company.dart';
import '../../company/presentation/company_form_page.dart';
import '../../ledger/domain/ledger_repository.dart';
import '../../notifications/application/approval_updates_controller.dart';
import '../../payables/domain/payables_repository.dart';
import '../../receivables/domain/receivables_repository.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../../transactions/domain/transactions_repository.dart';
import '../domain/dashboard_snapshot.dart';
import 'insight_page.dart';
import 'widgets/activity_chart.dart';
import 'widgets/finance_donut.dart';
import 'widgets/dashboard_panel.dart';
import 'widgets/recent_transaction_tile.dart';
import '../../../core/widgets/squircle_icon_badge.dart';
import '../../../core/constants/app_icons.dart';

/// Beranda: saldo kas, arus kas bulan berjalan, piutang, utang, dan transaksi
/// terbaru. Semua dihitung di memori dari transaksi `approved`.
class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.company,
    required this.ledgerRepository,
    required this.chartRepository,
    required this.receivablesRepository,
    this.payablesRepository,
    this.transactionsRepository,
    this.userName,
    this.reminders,
    this.approvalUpdates,
  });
  final CompanyContext company;
  final LedgerRepository ledgerRepository;
  final ChartOfAccountsRepository chartRepository;
  final ReceivablesRepository receivablesRepository;
  final PayablesRepository? payablesRepository;

  /// Opsional: dipakai hanya untuk menghitung transaksi `pending` agar
  /// pengguna tahu kenapa saldo belum berubah.
  final TransactionsRepository? transactionsRepository;
  final String? userName;

  /// Opsional: penjadwal notifikasi jatuh tempo.
  final ReminderNotifier? reminders;

  /// Opsional: kabar persetujuan transaksi untuk lonceng notifikasi.
  final ApprovalUpdatesController? approvalUpdates;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

// State beranda: DashboardController mengambil ledger, akun, piutang, dan utang lalu menghitung ringkasannya.
class _DashboardPageState extends State<DashboardPage> {
  late final _controller = DashboardController(
    ledgerRepository: widget.ledgerRepository,
    chartRepository: widget.chartRepository,
    receivablesRepository: widget.receivablesRepository,
    payablesRepository: widget.payablesRepository,
    companyId: widget.company.company.id,
    reminders: widget.reminders,
  );

  /// Jumlah transaksi menunggu persetujuan. Gagal dimuat cukup disembunyikan;
  /// tidak memengaruhi ringkasan utama.
  late final Stream<int>? _pendingCount = () {
    final repo = widget.transactionsRepository;
    if (repo == null) return null;
    return _safe(() => repo.watchTransactions(widget.company.company.id))
        .map(
          (items) => items
              .where((tx) => tx.status == TransactionStatus.pending)
              .length,
        )
        .handleError((Object _) {});
  }();

  // Membungkus pembuatan stream agar error saat membuat stream ikut tertangkap oleh handleError.
  static Stream<T> _safe<T>(Stream<T> Function() create) async* {
    yield* create();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // StreamBuilder (jumlah pending) + ListenableBuilder (data ringkasan) -> tampilan beranda dibangun ulang otomatis.
  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    stream: _pendingCount,
    builder: (context, pending) => ListenableBuilder(
      listenable: _controller,
      builder: (context, _) => _DashboardView(
        company: widget.company,
        userName: widget.userName,
        snapshot: _controller.snapshot,
        loading: _controller.loading,
        error: _controller.loadError,
        onRetry: _controller.retry,
        pendingCount: pending.data ?? 0,
        approvalUpdates: widget.approvalUpdates,
      ),
    ),
  );
}

/// Jeda muncul bertahap per bagian.
Duration _step(int i) => Duration(milliseconds: 70 * i);

// Tampilan beranda yang sebenarnya; hanya menerima data jadi (tanpa logika ambil data).
class _DashboardView extends StatelessWidget {
  const _DashboardView({
    required this.company,
    required this.userName,
    required this.snapshot,
    required this.loading,
    required this.error,
    required this.onRetry,
    this.pendingCount = 0,
    this.approvalUpdates,
  });
  final ApprovalUpdatesController? approvalUpdates;
  final CompanyContext company;
  final String? userName;
  final int pendingCount;
  final DashboardSnapshot? snapshot;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  // Teks keterangan: 'Memuat...' saat loading, teks asli jika data siap.
  String _caption(String ready) => loading
      ? 'Memuat data…'
      : error != null
      ? 'Data belum tersedia'
      : ready;

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    // narrow = layar sempit atau teks diperbesar, supaya layout disesuaikan dan tidak overflow.
    final narrow =
        MediaQuery.textScalerOf(context).scale(1) > 1.4 ||
        MediaQuery.sizeOf(context).width < 300;
    return SingleChildScrollView(
      key: const PageStorageKey('dashboard'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeSlideIn(
            child: _Header(company: company, updates: approvalUpdates),
          ),
          const SizedBox(height: 20),
          FadeSlideIn(
            delay: _step(1),
            child: _Greeting(
              name: userName ?? 'Pengguna Finova',
              role: company.role.label,
              compact: narrow,
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 16),
            AuthMessage(message: error!),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ],
          const SizedBox(height: 18),
          FadeSlideIn(
            delay: _step(2),
            child: _BalanceCard(
              snapshot: s,
              loading: loading,
              onTap: s == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => InsightPage(snapshot: s),
                      ),
                    ),
            ),
          ),
          if (pendingCount > 0) ...[
            const SizedBox(height: 14),
            FadeSlideIn(
              child: _PendingNotice(
                count: pendingCount,
                isManager: company.role == CompanyRole.manager,
              ),
            ),
          ],
          if (s != null && !s.receivableReminder.isEmpty) ...[
            const SizedBox(height: 14),
            FadeSlideIn(
              child: _DueReminderCard(
                title: 'Piutang',
                reminder: s.receivableReminder,
                color: AppColors.purple,
                icon: AppIcons.receivable,
                path: '/receivables',
                action: 'ditagih',
              ),
            ),
          ],
          if (s != null && !s.payableReminder.isEmpty) ...[
            const SizedBox(height: 14),
            FadeSlideIn(
              child: _DueReminderCard(
                title: 'Utang',
                reminder: s.payableReminder,
                color: AppColors.orange,
                icon: AppIcons.payable,
                path: '/payables',
                action: 'dibayar',
              ),
            ),
          ],
          const SizedBox(height: 26),
          FadeSlideIn(
            delay: _step(3),
            child: const _SectionTitle('Ringkasan keuangan'),
          ),
          const SizedBox(height: 12),
          FadeSlideIn(
            delay: _step(4),
            child: FinanceDonut(
              key: const ValueKey('finance-donut'),
              loading: loading,
              centerTitle: 'Ringkasan',
              centerSubtitle: s?.period ?? '—',
              slices: [
                DonutSlice(
                  label: 'Pemasukan',
                  amount: s?.income ?? 0,
                  color: AppColors.mint,
                  icon: AppIcons.income,
                  onTap: () => context.go('/transactions'),
                  caption: _caption('Masuk ${s?.period ?? ''}'),
                ),
                DonutSlice(
                  label: 'Pengeluaran',
                  amount: s?.expense ?? 0,
                  color: AppColors.pink,
                  icon: AppIcons.expense,
                  onTap: () => context.go('/transactions'),
                  caption: _caption('Keluar ${s?.period ?? ''}'),
                ),
                DonutSlice(
                  label: 'Piutang',
                  amount: s?.receivables ?? 0,
                  color: AppColors.purple,
                  icon: AppIcons.receivable,
                  caption: _caption(
                    s == null || s.receivableCount == 0
                        ? 'Semua tagihan lunas'
                        : '${s.receivableCount} tagihan belum lunas',
                  ),
                  onTap: () => context.push('/receivables'),
                ),
                DonutSlice(
                  label: 'Utang',
                  amount: s?.payables ?? 0,
                  color: AppColors.orange,
                  icon: AppIcons.payable,
                  caption: _caption(
                    s == null || s.payableCount == 0
                        ? 'Semua utang lunas'
                        : '${s.payableCount} utang belum lunas',
                  ),
                  onTap: () => context.push('/payables'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          FadeSlideIn(
            delay: _step(8),
            child: const _SectionTitle('Akses cepat'),
          ),
          const SizedBox(height: 12),
          FadeSlideIn(
            delay: _step(9),
            child: _QuickActions(compact: narrow),
          ),
          const SizedBox(height: 26),
          FadeSlideIn(
            delay: _step(10),
            child: SectionHeading(
              title: 'Aktivitas keuangan',
              action: 'Laporan',
              onTap: () => context.push('/reports'),
            ),
          ),
          const SizedBox(height: 8),
          FadeSlideIn(
            delay: _step(11),
            child: ActivityChart(
              activity: s?.activity ?? const [],
              period: s?.period,
              loading: loading,
            ),
          ),
          const SizedBox(height: 26),
          FadeSlideIn(
            delay: _step(12),
            child: SectionHeading(
              title: 'Transaksi terbaru',
              action: 'Lihat semua',
              onTap: () => context.go('/transactions'),
            ),
          ),
          const SizedBox(height: 8),
          FadeSlideIn(
            delay: _step(13),
            child: DashboardPanel(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: _RecentList(snapshot: s, loading: loading, error: error),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Saldo dan arus kas hanya dari transaksi yang sudah disetujui. '
            'Tanda — berarti data belum tersedia, bukan saldo nol.',
            style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.6),
          ),
        ],
      ),
    );
  }
}

/// Penjelasan kenapa saldo belum berubah: transaksi baru masih `pending`
/// dan baru dihitung setelah disetujui Manager.
/// Pengingat jatuh tempo: tagihan terlambat dan yang jatuh tempo dalam
/// beberapa hari ke depan. Ketuk untuk membuka daftar tagihan.
class _DueReminderCard extends StatelessWidget {
  const _DueReminderCard({
    required this.title,
    required this.reminder,
    required this.color,
    required this.icon,
    required this.path,
    required this.action,
  });
  final String title;
  final DueReminder reminder;
  final Color color;
  final IconData icon;
  final String path;

  /// Kata kerja tindakan, mis. `ditagih` atau `dibayar`.
  final String action;

  @override
  Widget build(BuildContext context) {
    final late = reminder.overdue > 0;
    final accent = late ? AppColors.pink : color;
    final parts = [
      if (reminder.overdue > 0) '${reminder.overdue} terlambat',
      if (reminder.dueSoon > 0)
        '${reminder.dueSoon} jatuh tempo ≤ ${DueReminder.window} hari',
    ];
    return Semantics(
      button: true,
      child: Bouncy(
        onTap: () => context.push(path),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Color.lerp(Colors.white, accent, .10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withValues(alpha: .35)),
          ),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SquircleIconBadge(icon: icon, bgColor: color, size: 40),
                  Positioned(
                    right: -6,
                    top: -6,
                    child: SquircleIconBadge(
                      icon: AppIcons.reminder,
                      bgColor: accent,
                      size: 22,
                      showShadow: false,
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pengingat $title: ${parts.join(' · ')}',
                      style: const TextStyle(
                        color: AppColors.text,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      late
                          ? 'Segera $action agar tidak makin terlambat.'
                          : 'Siapkan agar $action tepat waktu.',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, size: 14, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

// Kartu info jumlah transaksi pending; ketuk untuk membuka halaman persetujuan.
class _PendingNotice extends StatelessWidget {
  const _PendingNotice({required this.count, required this.isManager});
  final int count;
  final bool isManager;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Bouncy(
      onTap: () => context.go('/approvals'),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Color.lerp(Colors.white, AppColors.orange, .12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.orange.withValues(alpha: .35)),
        ),
        child: Row(
          children: [
            const SquircleIconBadge(
              icon: Icons.hourglass_top_rounded,
              bgColor: AppColors.orange,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$count transaksi menunggu persetujuan',
                    style: const TextStyle(
                      color: AppColors.text,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isManager
                        ? 'Belum masuk saldo. Ketuk untuk menyetujui.'
                        : 'Belum masuk saldo sampai disetujui Manager.',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: AppColors.orange,
            ),
          ],
        ),
      ),
    ),
  );
}

// Judul kecil tiap bagian di beranda.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: Theme.of(context).textTheme.titleMedium
        ?.copyWith(fontWeight: FontWeight.w800),
  );
}

// Daftar beberapa transaksi terbaru (atau empty state jika belum ada).
class _RecentList extends StatelessWidget {
  const _RecentList({
    required this.snapshot,
    required this.loading,
    required this.error,
  });
  final DashboardSnapshot? snapshot;
  final bool loading;
  final String? error;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Column(
        children: [
          for (var i = 0; i < 3; i++)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: [
                  SkeletonBox(width: 42, height: 42, radius: 14),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBox(width: 150, height: 12),
                        SizedBox(height: 8),
                        SkeletonBox(width: 90, height: 10),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    final items = snapshot?.recentTransactions ?? const [];
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 8),
        child: Column(
          children: [
            const FinovaMascot(size: 64, wave: false),
            const SizedBox(height: 10),
            Text(
              error != null
                  ? 'Transaksi belum dapat dimuat.'
                  : 'Belum ada transaksi yang disetujui.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (final (i, tx) in items.indexed) ...[
          if (i > 0) const Divider(height: 1, color: AppColors.border),
          FadeSlideIn(
            delay: _step(i),
            offset: 12,
            child: RecentTransactionTile(transaction: tx),
          ),
        ],
      ],
    );
  }
}

// Baris atas beranda: logo/nama perusahaan, lonceng notifikasi, dan tombol pengaturan.
class _Header extends StatelessWidget {
  const _Header({required this.company, this.updates});
  final CompanyContext company;
  final ApprovalUpdatesController? updates;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: softShadow(),
        ),
        child: CompanyLogo.of(company.company, size: 42),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: AppColors.heroGradient.createShader,
              child: const Text(
                'finova',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                ),
              ),
            ),
            Text(
              company.company.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
      if (updates case final updates?) ...[
        ListenableBuilder(
          listenable: updates,
          builder: (context, _) => _NotificationBell(
            unread: updates.unreadCount,
            onTap: () => context.push('/notifications'),
          ),
        ),
        const SizedBox(width: 10),
      ],
      Bouncy(
        onTap: () => context.push('/settings'),
        child: Tooltip(
          message: 'Pengaturan',
          child: Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: softShadow(),
            ),
            child: const Icon(
              Icons.settings_rounded,
              size: 21,
              color: AppColors.primary,
            ),
          ),
        ),
      ),
    ],
  );
}

/// Lonceng kabar persetujuan dengan lencana jumlah yang belum dibaca.
class _NotificationBell extends StatelessWidget {
  const _NotificationBell({required this.unread, required this.onTap});
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Bouncy(
    onTap: onTap,
    child: Tooltip(
      message: unread == 0 ? 'Notifikasi' : '$unread notifikasi baru',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            key: const ValueKey('notification-bell'),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: softShadow(),
            ),
            child: Icon(
              unread == 0
                  ? Icons.notifications_rounded
                  : Icons.notifications_active_rounded,
              size: 21,
              color: AppColors.primary,
            ),
          ),
          if (unread > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                key: const ValueKey('notification-badge'),
                constraints: const BoxConstraints(minWidth: 19),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.pink,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Text(
                  unread > 9 ? '9+' : '$unread',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Kartu sapaan dengan maskot Novi yang melambai.
class _Greeting extends StatelessWidget {
  const _Greeting({
    required this.name,
    required this.role,
    required this.compact,
  });
  final String name;
  final String role;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Halo, $name 👋',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.4),
        ),
        const SizedBox(height: 4),
        const Text(
          'Yuk, intip kabar keuangan bisnismu hari ini!',
          style: TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const _Pill(
              icon: Icons.verified_rounded,
              label: 'Pembukuan IDR',
              color: AppColors.mint,
            ),
            Text(
              '$role · Anggota aktif',
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
        ),
      ],
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        boxShadow: softShadow(),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FinovaMascot(size: 52),
                const SizedBox(height: 8),
                text,
              ],
            )
          : Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.soft(AppColors.yellow, .22),
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(6),
                  child: const FinovaMascot(size: 62),
                ),
                const SizedBox(width: 14),
                Expanded(child: text),
              ],
            ),
    );
  }
}

// Pil kecil berisi teks, mis. peran pengguna.
class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.color});
  final IconData icon;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color.lerp(color, AppColors.text, .3),
            ),
          ),
        ),
      ],
    ),
  );
}

// Kartu utama berisi total saldo kas & bank; ketuk untuk membuka halaman insight.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.snapshot,
    required this.loading,
    this.onTap,
  });
  final DashboardSnapshot? snapshot;
  final bool loading;

  /// Membuka halaman insight.
  final VoidCallback? onTap;

  static const _radius = 30.0;

  String get _note => loading
      ? 'Memuat saldo kas & bank…'
      : snapshot == null
      ? 'Belum ada data saldo kas & bank'
      : snapshot!.hasCashAccounts
      ? 'Dari transaksi yang sudah disetujui'
      : 'Akun Kas/Bank belum tersedia';

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final showAmount = s != null && s.hasCashAccounts;
    final amountStyle = Theme.of(context).textTheme.headlineLarge?.copyWith(
      color: Colors.white,
      fontWeight: FontWeight.w900,
      letterSpacing: -1,
    );
    final card = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_radius),
        gradient: AppColors.heroGradient,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: .38),
            blurRadius: 30,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_radius),
        child: Stack(
          children: [
            // Bentuk-bentuk dekoratif: gelembung, koin, dan kilau.
            const Positioned(
              right: -46,
              top: -56,
              child: _Bubble(size: 180, alpha: .14),
            ),
            const Positioned(
              left: -30,
              bottom: -60,
              child: _Bubble(size: 130, alpha: .08),
            ),
            Positioned(
              right: 22,
              bottom: 18,
              child: Transform.rotate(
                angle: -.25,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.yellow,
                    border: Border.all(
                      color: const Color(0xFFFFE27A),
                      width: 4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .15),
                        blurRadius: 10,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'Rp',
                    style: TextStyle(
                      color: Color(0xFF9A6A00),
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
            const Positioned(right: 90, top: 20, child: _Sparkle(size: 14)),
            const Positioned(right: 30, top: 70, child: _Sparkle(size: 9)),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SquircleIconBadge(
                        icon: Icons.account_balance_wallet_rounded,
                        bgColor: Colors.white.withValues(alpha: .2),
                        size: 34,
                        showShadow: false,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Total saldo kas & bank',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (loading)
                    SkeletonBox(
                      width: 200,
                      height: 34,
                      color: Colors.white.withValues(alpha: .2),
                    )
                  else
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: showAmount
                          ? CountUpRupiah(
                              amount: s.cashBalance,
                              style: amountStyle,
                              duration: const Duration(milliseconds: 1200),
                            )
                          : Text('—', style: amountStyle),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    _note,
                    style: const TextStyle(
                      color: Color(0xFFE0E7FF),
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (s != null)
                    _NetFlowRow(period: s.period, net: s.income - s.expense),
                  const SizedBox(height: 12),
                  Container(
                    key: const ValueKey('balance-insight'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.insights_rounded,
                          size: 18,
                          color: AppColors.primaryDeep,
                        ),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Lihat insight keuangan',
                            style: TextStyle(
                              color: AppColors.primaryDeep,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColors.primaryDeep,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      child: Bouncy(onTap: onTap, child: card),
    );
  }
}

// Lingkaran transparan untuk hiasan kartu saldo.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.size, required this.alpha});
  final double size;
  final double alpha;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white.withValues(alpha: alpha),
    ),
  );
}

/// Bintang kilau.
class _Sparkle extends StatelessWidget {
  const _Sparkle({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) => Icon(
    Icons.auto_awesome,
    size: size,
    color: Colors.white.withValues(alpha: .8),
  );
}

/// Satu baris arus kas bersih bulan berjalan (pemasukan − pengeluaran).
class _NetFlowRow extends StatelessWidget {
  const _NetFlowRow({required this.period, required this.net});
  final String period;
  final int net;

  @override
  Widget build(BuildContext context) {
    final up = net >= 0;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: up ? AppColors.mint : AppColors.pink,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            up ? Icons.trending_up_rounded : Icons.trending_down_rounded,
            size: 16,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'Arus kas bersih $period  '),
                TextSpan(
                  text: up ? '+${formatRupiah(net)}' : formatRupiah(net),
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ],
            ),
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

// Tombol pintasan cepat: Kas & Bank, Piutang, Utang, dan Menu.
class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.compact});
  final bool compact;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth < 280 || compact ? 2 : 4;
      final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
      final actions = [
        (
          'Kas & Bank',
          Icons.account_balance_wallet_rounded,
          AppColors.primary,
          () => context.push('/accounts'),
        ),
        (
          'Piutang',
          AppIcons.receivable,
          AppColors.purple,
          () => context.push('/receivables'),
        ),
        (
          'Utang',
          AppIcons.payable,
          AppColors.orange,
          () => context.push('/payables'),
        ),
        (
          'Semua menu',
          Icons.apps_rounded,
          AppColors.pink,
          () => context.go('/menu'),
        ),
      ];
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (label, icon, color, onTap) in actions)
            SizedBox(
              width: width,
              child: _QuickAction(
                label: label,
                icon: icon,
                color: color,
                onTap: onTap,
              ),
            ),
        ],
      );
    },
  );
}

// Satu tombol pintasan: ikon berwarna + label.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Bouncy(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: softShadow(color),
        ),
        child: Column(
          children: [
            SquircleIconBadge(icon: icon, bgColor: color, size: 46),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );
}
