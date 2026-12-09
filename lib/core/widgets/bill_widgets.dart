import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../utils/rupiah.dart';
import 'finova_card.dart';
import 'page_header.dart';

/// Widget bersama untuk modul tagihan (piutang & utang) bergaya playful.

/// Badge status tagihan; warna dan ikon dipilih dari teks labelnya.
class BillStatusBadge extends StatelessWidget {
  const BillStatusBadge({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final (color, foreground, icon) = switch (label) {
      'Menunggu persetujuan' => (
        AppColors.yellow,
        const Color(0xFF854D0E),
        Icons.hourglass_top_rounded,
      ),
      'Ditolak' => (
        AppColors.pink,
        const Color(0xFFA3174F),
        Icons.cancel_rounded,
      ),
      'Terlambat' => (
        AppColors.orange,
        const Color(0xFF9A3B0B),
        Icons.warning_amber_rounded,
      ),
      'Lunas' => (
        AppColors.mint,
        const Color(0xFF0B6B52),
        Icons.check_circle_rounded,
      ),
      'Sebagian' || 'Dibayar sebagian' => (
        AppColors.sky,
        const Color(0xFF075985),
        Icons.timelapse_rounded,
      ),
      _ => (AppColors.primary, AppColors.primaryDeep, Icons.schedule_rounded),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(
        color: AppColors.soft(color, .22),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu satu tagihan di daftar piutang/utang.
class BillCard extends StatelessWidget {
  const BillCard({
    super.key,
    required this.partyName,
    required this.number,
    required this.amount,
    required this.remaining,
    required this.dueDate,
    required this.statusLabel,
    required this.icon,
    required this.color,
    required this.onTap,
    this.actions = const [],
  });
  final String partyName;
  final String number;
  final int amount;
  final int remaining;
  final String dueDate;
  final String statusLabel;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  /// Tombol aksi (Edit/Hapus) di bawah kartu; kosong bila tidak bisa diubah.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => FinovaCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconBubble(icon: icon, color: color, filled: false),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            partyName,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Nomor $number',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        formatRupiah(amount),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.soft(color, .10),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      _MiniStat(
                        label: 'Sisa tagihan',
                        value: formatRupiah(remaining),
                      ),
                      _MiniStat(label: 'Jatuh tempo', value: dueDate),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: BillStatusBadge(label: statusLabel),
                ),
              ],
            ),
          ),
        ),
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: actions,
            ),
          ),
      ],
    ),
  );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      const SizedBox(height: 2),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
    ],
  );
}

/// Judul kelompok daftar tagihan beserta jumlah itemnya.
class BillSectionTitle extends StatelessWidget {
  const BillSectionTitle({
    super.key,
    required this.title,
    required this.count,
    required this.color,
  });
  final String title;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(width: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.soft(color, .18),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '$count',
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ],
  );
}

/// Baris kosong ringan untuk sub-kelompok (tanpa maskot agar tidak ramai).
class BillEmptyLine extends StatelessWidget {
  const BillEmptyLine({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .7),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      children: [
        const Icon(
          Icons.check_circle_outline_rounded,
          size: 18,
          color: AppColors.muted,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message, style: const TextStyle(color: AppColors.muted)),
        ),
      ],
    ),
  );
}

/// Kartu pahlawan di halaman detail tagihan: nama pihak, sisa tagihan,
/// dan bilah kemajuan pelunasan.
class BillHeroCard extends StatelessWidget {
  const BillHeroCard({
    super.key,
    required this.partyName,
    required this.number,
    required this.amount,
    required this.remaining,
    required this.statusLabel,
    required this.icon,
    required this.color,
  });
  final String partyName;
  final String number;
  final int amount;
  final int remaining;
  final String statusLabel;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final paid = amount <= 0
        ? 0.0
        : ((amount - remaining) / amount).clamp(0.0, 1.0);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color, Color.lerp(color, AppColors.purple, .45)!],
        ),
        boxShadow: softShadow(color),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -28,
            top: -32,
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
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            partyName,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Nomor $number',
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .2),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(icon, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Sisa tagihan',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatRupiah(remaining),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: paid),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 8,
                      color: AppColors.yellow,
                      backgroundColor: Colors.white.withValues(alpha: .25),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${(paid * 100).round()}% terbayar dari '
                      '${formatRupiah(amount)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: BillStatusBadge(label: statusLabel),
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

/// Baris label–nilai di kartu rincian.
class DetailLine extends StatelessWidget {
  const DetailLine(this.label, this.value, {super.key, this.icon});
  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: AppColors.muted),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(label, style: const TextStyle(color: AppColors.muted)),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

/// Kotak info lembut (ikon + teks), mis. catatan alur persetujuan.
class InfoNote extends StatelessWidget {
  const InfoNote({
    super.key,
    required this.message,
    this.color = AppColors.primary,
    this.icon = Icons.info_outline_rounded,
  });
  final String message;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.soft(color, .10),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(fontSize: 13, height: 1.5),
          ),
        ),
      ],
    ),
  );
}

/// Kartu berwarna pembungkus kolom nominal di form tagihan.
class AmountFieldCard extends StatelessWidget {
  const AmountFieldCard({
    super.key,
    required this.color,
    required this.icon,
    required this.child,
  });
  final Color color;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.soft(color, .16),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      children: [
        IconBubble(icon: icon, color: color),
        const SizedBox(width: 12),
        Expanded(child: child),
      ],
    ),
  );
}
