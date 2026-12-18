import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/list_section.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../domain/dashboard_snapshot.dart';
import 'widgets/activity_chart.dart';

/// Insight keuangan: perbandingan pemasukan–pengeluaran bulan berjalan dan
/// piutang–utang yang belum lunas, beserta catatan singkat yang mudah dibaca.
class InsightPage extends StatelessWidget {
  const InsightPage({super.key, required this.snapshot});
  final DashboardSnapshot snapshot;

  // Menyusun halaman insight dari snapshot dashboard: ringkasan, grafik perbandingan, dan catatan.
  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    final net = s.income - s.expense;
    final position = s.receivables - s.payables;
    return Scaffold(
      appBar: AppBar(title: const Text('Insight keuangan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          FadeSlideIn(
            child: _HeroSummary(
              balance: s.hasCashAccounts ? s.cashBalance : null,
              period: s.period,
              net: net,
            ),
          ),
          const SizedBox(height: 20),
          const SectionLabel('Pemasukan vs pengeluaran'),
          FadeSlideIn(
            delay: staggerDelay(1),
            child: _CompareCard(
              key: const ValueKey('insight-cashflow'),
              left: _Bar(
                'Pemasukan',
                s.income,
                AppColors.mint,
                AppIcons.income,
              ),
              right: _Bar(
                'Pengeluaran',
                s.expense,
                AppColors.pink,
                AppIcons.expense,
              ),
              resultLabel: net >= 0 ? 'Surplus' : 'Defisit',
              result: net,
              note: _cashflowNote(s.income, s.expense),
            ),
          ),
          const SizedBox(height: 20),
          const SectionLabel('Piutang vs utang'),
          FadeSlideIn(
            delay: staggerDelay(2),
            child: _CompareCard(
              key: const ValueKey('insight-bills'),
              left: _Bar(
                'Piutang',
                s.receivables,
                AppColors.purple,
                AppIcons.receivable,
                detail: '${s.receivableCount} tagihan belum lunas',
                onTap: () => context.push('/receivables'),
              ),
              right: _Bar(
                'Utang',
                s.payables,
                AppColors.orange,
                AppIcons.payable,
                detail: '${s.payableCount} utang belum lunas',
                onTap: () => context.push('/payables'),
              ),
              resultLabel: 'Posisi bersih',
              result: position,
              note: _billsNote(s),
            ),
          ),
          const SizedBox(height: 20),
          const SectionLabel('Aktivitas per minggu'),
          FadeSlideIn(
            delay: staggerDelay(3),
            child: ActivityChart(activity: s.activity, period: s.period),
          ),
          const SizedBox(height: 16),
          const Text(
            'Dihitung dari transaksi dan tagihan yang sudah disetujui.',
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  // Membuat kalimat catatan arus kas, mis. pemasukan lebih besar dari pengeluaran.
  static String _cashflowNote(int income, int expense) {
    if (income == 0 && expense == 0) {
      return 'Belum ada transaksi disetujui bulan ini.';
    }
    if (income == 0) {
      return 'Belum ada pemasukan bulan ini, semua arus kas masih keluar.';
    }
    final ratio = (expense * 100 / income).round();
    if (ratio <= 50) {
      return 'Pengeluaran hanya $ratio% dari pemasukan. Arus kas sehat.';
    }
    if (ratio <= 100) {
      return 'Pengeluaran $ratio% dari pemasukan. Masih aman, tetap pantau.';
    }
    return 'Pengeluaran $ratio% dari pemasukan. Pengeluaran melebihi '
        'pemasukan, cek pos terbesar.';
  }

  // Membuat kalimat catatan piutang vs utang yang belum lunas.
  static String _billsNote(DashboardSnapshot s) {
    final late = s.receivableReminder.overdue + s.payableReminder.overdue;
    final parts = <String>[
      if (s.receivables == 0 && s.payables == 0)
        'Tidak ada piutang maupun utang yang belum lunas.'
      else if (s.receivables >= s.payables)
        'Piutang lebih besar dari utang: dana yang akan masuk cukup untuk '
            'menutup kewajiban.'
      else
        'Utang lebih besar dari piutang: siapkan kas untuk pembayaran.',
      if (late > 0) '$late tagihan sudah lewat jatuh tempo.',
    ];
    return parts.join(' ');
  }
}

// Kartu ringkasan di bagian atas halaman insight.
class _HeroSummary extends StatelessWidget {
  const _HeroSummary({
    required this.balance,
    required this.period,
    required this.net,
  });
  final int? balance;
  final String period;
  final int net;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: AppColors.heroGradient,
      borderRadius: BorderRadius.circular(16),
      boxShadow: softShadow(),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Total saldo kas & bank',
          style: TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            balance == null ? '—' : formatRupiah(balance!),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 30,
              fontWeight: FontWeight.w900,
              letterSpacing: -1,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            'Arus kas bersih $period: ${_signed(net)}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: net >= 0
                  ? const Color(0xFF0F8A6A)
                  : const Color(0xFFD1236E),
            ),
          ),
        ),
      ],
    ),
  );
}

// Format nominal dengan tanda + atau -.
String _signed(int value) =>
    value >= 0 ? '+${formatRupiah(value)}' : formatRupiah(value);

// Data satu batang grafik: label, nilai, warna, dan aksi saat diketuk.
class _Bar {
  const _Bar(
    this.label,
    this.amount,
    this.color,
    this.icon, {
    this.detail,
    this.onTap,
  });
  final String label;
  final int amount;
  final Color color;
  final IconData icon;
  final String? detail;
  final VoidCallback? onTap;
}

// Kartu perbandingan dua batang (mis. pemasukan vs pengeluaran).
class _CompareCard extends StatelessWidget {
  const _CompareCard({
    super.key,
    required this.left,
    required this.right,
    required this.resultLabel,
    required this.result,
    required this.note,
  });
  final _Bar left;
  final _Bar right;
  final String resultLabel;
  final int result;
  final String note;

  @override
  Widget build(BuildContext context) {
    final max = math.max(1, math.max(left.amount, right.amount));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: softShadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final bar in [left, right]) ...[
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: bar.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(bar.icon, size: 18, color: bar.color),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            bar.label,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          formatRupiah(bar.amount),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (bar.onTap != null)
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: AppColors.muted,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: bar.amount / max),
                        duration: const Duration(milliseconds: 800),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => LinearProgressIndicator(
                          value: value,
                          minHeight: 12,
                          color: bar.color,
                          backgroundColor: AppColors.surface,
                        ),
                      ),
                    ),
                    if (bar.detail != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        bar.detail!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
          const Divider(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  resultLabel,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
              ),
              Text(
                _signed(result),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: result >= 0
                      ? const Color(0xFF0F8A6A)
                      : const Color(0xFFD1236E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.lightbulb_rounded,
                  size: 18,
                  color: AppColors.orange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    note,
                    style: const TextStyle(fontSize: 12, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
