import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/rupiah.dart';
import '../../domain/dashboard_snapshot.dart';
import 'dashboard_panel.dart';

// Grafik batang aktivitas pemasukan dan pengeluaran per minggu.
class ActivityChart extends StatelessWidget {
  const ActivityChart({
    super.key,
    required this.activity,
    this.period,
    this.loading = false,
  });
  final List<CashActivity> activity;
  final String? period;
  final bool loading;

  static const _height = 150.0;

  // Format label sumbu Y dalam juta (mis. 1,5 jt).
  String _axis(num value) =>
      '${(value / 1000000).toStringAsFixed(1).replaceAll('.', ',')} jt';

  // Hitung nilai maksimum untuk skala, lalu gambar garis bantu, batang, label, dan legenda.
  @override
  Widget build(BuildContext context) {
    final maxAmount = activity.fold<int>(
      0,
      (value, item) => math.max(value, math.max(item.income, item.expense)),
    );
    final income = activity.fold(0, (sum, item) => sum + item.income);
    final expense = activity.fold(0, (sum, item) => sum + item.expense);
    return DashboardPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            period == null
                ? 'Arus kas disetujui'
                : 'Arus kas disetujui · $period',
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              _Legend(
                label: 'Pemasukan',
                amount: loading ? null : income,
                color: AppColors.primary,
              ),
              _Legend(
                label: 'Pengeluaran',
                amount: loading ? null : expense,
                color: AppColors.pink,
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (loading)
            const SkeletonBox(height: _height, radius: 14)
          else if (activity.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.insights_rounded,
                    color: AppColors.muted,
                    size: 28,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Belum ada aktivitas pada periode ini.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: _height,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(_axis(maxAmount), style: _axisStyle),
                      Text(_axis(maxAmount / 2), style: _axisStyle),
                      const Text('0', style: _axisStyle),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: _height,
                    child: Stack(
                      children: [
                        const Positioned.fill(child: _GridLines()),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final item in activity)
                              Expanded(
                                child: Semantics(
                                  label:
                                      '${item.label}: pemasukan ${formatRupiah(item.income)}, '
                                      'pengeluaran ${formatRupiah(item.expense)}',
                                  child: ExcludeSemantics(
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        _Bar(
                                          value: item.income,
                                          maxAmount: maxAmount,
                                          color: AppColors.primary,
                                        ),
                                        const SizedBox(width: 4),
                                        _Bar(
                                          value: item.expense,
                                          maxAmount: maxAmount,
                                          color: AppColors.pink,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                // Lebar label sumbu dibiarkan fleksibel; label minggu
                // diselaraskan dengan area batang.
                Opacity(
                  opacity: 0,
                  child: Text(_axis(maxAmount), style: _axisStyle),
                ),
                const SizedBox(width: 10),
                for (final item in activity)
                  Expanded(
                    child: Text(
                      item.label,
                      textAlign: TextAlign.center,
                      style: _axisStyle,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static const _axisStyle = TextStyle(fontSize: 10, color: AppColors.muted);
}

// Garis-garis horizontal sebagai bantuan membaca nilai.
class _GridLines extends StatelessWidget {
  const _GridLines();
  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (var i = 0; i < 3; i++)
        Container(
          height: 1,
          color: i == 2
              ? AppColors.border
              : AppColors.border.withValues(alpha: .55),
        ),
    ],
  );
}

// Satu batang grafik; tingginya sebanding dengan nilai terhadap nilai maksimum.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.value,
    required this.maxAmount,
    required this.color,
  });
  final int value;
  final int maxAmount;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final ratio = maxAmount == 0 ? 0.0 : value / maxAmount;
    return Flexible(
      child: Container(
        width: 14,
        height: value == 0 ? 0 : math.max(4, ratio * ActivityChart._height),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color, color.withValues(alpha: .55)],
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: .22),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
      ),
    );
  }
}

// Keterangan warna (legenda) grafik.
class _Legend extends StatelessWidget {
  const _Legend({
    required this.label,
    required this.amount,
    required this.color,
  });
  final String label;
  final int? amount;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .06),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text.rich(
            TextSpan(
              text: '$label  ',
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
              children: [
                TextSpan(
                  text: amount == null ? '—' : formatRupiah(amount!),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
