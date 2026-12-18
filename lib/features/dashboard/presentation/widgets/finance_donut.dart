import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/rupiah.dart';
import 'dashboard_panel.dart';

/// Satu potongan lingkaran.
class DonutSlice {
  const DonutSlice({
    required this.label,
    required this.amount,
    required this.color,
    required this.caption,
    this.icon = Icons.circle,
    this.onTap,
  });
  final String label;
  final int amount;
  final Color color;
  final IconData icon;

  /// Keterangan kecil, mis. "Masuk Desember 2026".
  final String caption;

  /// Aksi lanjutan (mis. membuka daftar piutang) dari panel detail.
  final VoidCallback? onTap;
}

/// Lingkaran interaktif pemasukan, pengeluaran, piutang, dan utang.
///
/// Ketuk potongan atau legenda untuk menyorotnya: potongan menebal dan
/// menonjol, yang lain meredup, dan tengah lingkaran menampilkan nominal
/// serta porsinya. Ketuk lagi untuk kembali ke ringkasan.
class FinanceDonut extends StatefulWidget {
  const FinanceDonut({
    super.key,
    required this.slices,
    required this.centerTitle,
    required this.centerSubtitle,
    this.loading = false,
  });
  final List<DonutSlice> slices;
  final String centerTitle;
  final String centerSubtitle;
  final bool loading;

  @override
  State<FinanceDonut> createState() => _FinanceDonutState();
}

// State donut: menyimpan potongan yang dipilih dan animasi saat pertama muncul.
class _FinanceDonutState extends State<FinanceDonut>
    with SingleTickerProviderStateMixin {
  int? _selected;

  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  // Jalankan animasi intro saat widget pertama kali tampil.
  @override
  void initState() {
    super.initState();
    if (!widget.loading) _intro.forward();
  }

  // Putar ulang animasi intro saat data selesai dimuat.
  @override
  void didUpdateWidget(FinanceDonut old) {
    super.didUpdateWidget(old);
    if (old.loading && !widget.loading) _intro.forward(from: 0);
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  // Nilai tiap potongan dan totalnya, dipakai untuk menghitung persentase.
  List<int> get _values => [
    for (final s in widget.slices) math.max(0, s.amount),
  ];
  int get _total => _values.fold(0, (a, b) => a + b);

  // Pilih/batalkan pilihan potongan (ketuk lagi = kembali ke ringkasan).
  void _select(int? index) {
    HapticFeedback.selectionClick();
    setState(() => _selected = index == _selected ? null : index);
  }

  /// Mencari potongan dari titik sentuh (sudut dari arah jam 12).
  void _onTapCircle(Offset local, double size) {
    final vector = local - Offset(size / 2, size / 2);
    final distance = vector.distance;
    final outer = size / 2;
    if (distance < outer * .45 || distance > outer + 8 || _total == 0) {
      _select(null);
      return;
    }
    var angle = math.atan2(vector.dy, vector.dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;
    var start = 0.0;
    for (var i = 0; i < _values.length; i++) {
      final sweep = math.pi * 2 * _values[i] / _total;
      if (_values[i] > 0 && angle >= start && angle < start + sweep) {
        _select(i);
        return;
      }
      start += sweep;
    }
  }

  // Susunan: donut (CustomPaint) + label tengah, legenda, dan panel detail potongan terpilih.
  @override
  Widget build(BuildContext context) {
    final total = _total;
    final selected = _selected;
    final slice = selected == null ? null : widget.slices[selected];
    final percent = slice == null || total == 0
        ? null
        : _values[selected!] * 100 / total;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: softShadow(),
      ),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final size = math.min(230.0, constraints.maxWidth);
              return GestureDetector(
                key: const ValueKey('donut-circle'),
                behavior: HitTestBehavior.opaque,
                onTapUp: widget.loading
                    ? null
                    : (details) => _onTapCircle(details.localPosition, size),
                child: SizedBox.square(
                  dimension: size,
                  child: AnimatedBuilder(
                    animation: _intro,
                    builder: (context, _) => TweenAnimationBuilder<double>(
                      // Sorotan berpindah halus saat pilihan berganti.
                      tween: Tween(end: selected == null ? 0 : 1),
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      builder: (context, focus, _) => CustomPaint(
                        painter: _DonutPainter(
                          values: _values,
                          colors: [for (final s in widget.slices) s.color],
                          progress: Curves.easeOutCubic.transform(_intro.value),
                          selected: selected,
                          focus: focus,
                        ),
                        child: Center(
                          child: _CenterLabel(
                            loading: widget.loading,
                            empty: total == 0,
                            title: slice?.label ?? widget.centerTitle,
                            value: slice == null
                                ? widget.centerSubtitle
                                : formatRupiah(slice.amount),
                            detail: percent == null
                                ? 'Ketuk lingkaran'
                                : '${percent.toStringAsFixed(percent < 10 ? 1 : 0)}% dari total',
                            color: slice?.color,
                            maxWidth: size * .5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow =
                  constraints.maxWidth < 300 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.4;
              final columns = narrow ? 1 : 2;
              final width =
                  (constraints.maxWidth - (columns - 1) * 10) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, s) in widget.slices.indexed)
                    SizedBox(
                      width: width,
                      child: _Legend(
                        slice: s,
                        percent: total == 0 || widget.loading
                            ? null
                            : (_values[i] * 100 / total).round(),
                        loading: widget.loading,
                        active: selected == i,
                        dimmed: selected != null && selected != i,
                        onTap: () => _select(i),
                      ),
                    ),
                ],
              );
            },
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            child: slice?.onTap == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        key: const ValueKey('donut-open'),
                        style: FilledButton.styleFrom(
                          backgroundColor: slice!.color,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: slice.onTap,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(
                          'Lihat detail ${slice.label.toLowerCase()}',
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// Teks di tengah donut: total atau nominal + persentase potongan terpilih.
class _CenterLabel extends StatelessWidget {
  const _CenterLabel({
    required this.loading,
    required this.empty,
    required this.title,
    required this.value,
    required this.detail,
    required this.color,
    required this.maxWidth,
  });
  final bool loading;
  final bool empty;
  final String title;
  final String value;
  final String detail;
  final Color? color;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final tint = color;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: .9, end: 1.0).animate(animation),
            child: child,
          ),
        ),
        child: Column(
          key: ValueKey('$title|$value'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: tint == null
                    ? AppColors.muted
                    : Color.lerp(tint, Colors.black, .25),
              ),
            ),
            const SizedBox(height: 4),
            if (loading)
              const SkeletonBox(width: 80, height: 16)
            else
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -.4,
                    color: AppColors.text,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: tint == null
                    ? AppColors.surface
                    : Color.lerp(Colors.white, tint, .16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                loading ? 'Memuat…' : (empty ? 'Belum ada data' : detail),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: tint == null
                      ? AppColors.muted
                      : Color.lerp(tint, Colors.black, .3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Satu baris legenda yang bisa diketuk untuk memilih potongan.
class _Legend extends StatelessWidget {
  const _Legend({
    required this.slice,
    required this.percent,
    required this.loading,
    required this.active,
    required this.dimmed,
    required this.onTap,
  });
  final DonutSlice slice;
  final int? percent;
  final bool loading;
  final bool active;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    duration: const Duration(milliseconds: 200),
    opacity: dimmed ? .55 : 1,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: Color.lerp(Colors.white, slice.color, active ? .16 : .06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: active ? slice.color : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('donut-${slice.label}'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(slice.color, Colors.white, .2)!,
                        slice.color,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(slice.icon, size: 18, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              slice.label,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (percent != null)
                            Text(
                              '$percent%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: Color.lerp(
                                  slice.color,
                                  Colors.black,
                                  .3,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      if (loading)
                        const SkeletonBox(width: 70, height: 12)
                      else
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatRupiah(slice.amount),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                      Text(
                        slice.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

// Painter yang menggambar busur-busur donut di Canvas.
class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.values,
    required this.colors,
    required this.progress,
    required this.selected,
    required this.focus,
  });
  final List<int> values;
  final List<Color> colors;
  final double progress;
  final int? selected;

  /// 0..1: kekuatan sorotan potongan terpilih.
  final double focus;

  static const _stroke = 28.0;
  static const _gap = .07;

  // Hitung sudut tiap potongan dari nilainya, lalu gambar busur satu per satu.
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - _stroke / 2 - 10;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Lingkar dasar dan garis tipis di bagian dalam.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..color = AppColors.surface,
    );
    canvas.drawCircle(
      center,
      radius - _stroke / 2 - 10,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = AppColors.border,
    );

    final total = values.fold<int>(0, (a, b) => a + b);
    if (total == 0 || progress == 0) return;
    final active = values.where((v) => v > 0).length;
    final rounded = active > 1;
    final gap = rounded ? _gap : 0.0;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = math.pi * 2 * values[i] / total * progress;
      final isSelected = i == selected;
      final dim = selected != null && !isSelected;
      final color = dim
          ? Color.lerp(colors[i], Colors.white, .6 * focus)!
          : colors[i];
      final width = _stroke + (isSelected ? 10 * focus : 0);
      // Potongan terpilih menonjol sedikit keluar dari pusat.
      final mid = start + sweep / 2;
      final push = isSelected ? 7 * focus : 0.0;
      final arcRect = rect.shift(
        Offset(math.cos(mid) * push, math.sin(mid) * push),
      );
      // Ujung bulat menambah panjang; dipangkas agar celah tetap tampak.
      final capTrim = rounded ? (width / 2) / radius : 0.0;
      final drawStart = start + gap / 2 + capTrim;
      final drawSweep = sweep - gap - capTrim * 2;
      if (drawSweep <= 0.001) {
        // Potongan sangat kecil: cukup titik bulat.
        canvas.drawCircle(
          arcRect.center +
              Offset(math.cos(mid) * radius, math.sin(mid) * radius),
          width / 2,
          Paint()..color = color,
        );
        start += sweep;
        continue;
      }
      if (isSelected && focus > 0) {
        canvas.drawArc(
          arcRect,
          drawStart,
          drawSweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width + 8
            ..strokeCap = rounded ? StrokeCap.round : StrokeCap.butt
            ..color = colors[i].withValues(alpha: .22 * focus)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
        );
      }
      canvas.drawArc(
        arcRect,
        drawStart,
        drawSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = rounded ? StrokeCap.round : StrokeCap.butt
          ..shader = SweepGradient(
            transform: GradientRotation(drawStart),
            colors: [Color.lerp(color, Colors.white, .25)!, color],
            stops: [0, (drawSweep / (math.pi * 2)).clamp(.01, 1)],
          ).createShader(arcRect),
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.progress != progress ||
      old.selected != selected ||
      old.focus != focus ||
      !_sameValues(old.values, values);

  static bool _sameValues(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
