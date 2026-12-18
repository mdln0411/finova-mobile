import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/rupiah.dart';

/// True bila pengguna meminta animasi dikurangi (pengaturan aksesibilitas).
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Memunculkan [child] sekali: memudar sambil naik sedikit. Pakai [delay]
/// berbeda untuk efek muncul bertahap (stagger). Tidak berulang, jadi aman
/// untuk `pumpAndSettle` di test.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 520),
    this.offset = 24,
  });
  final Widget child;
  final Duration delay;
  final Duration duration;

  /// Jarak geser awal dalam piksel (positif = dari bawah).
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

// State animasi FadeSlideIn: opacity dan posisi dihitung dari satu controller.
class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  // Jeda dimasukkan ke durasi lewat Interval, jadi tidak ada Timer terpisah.
  late final _total = widget.delay + widget.duration;
  late final _controller = AnimationController(vsync: this, duration: _total);
  late final _start =
      widget.delay.inMicroseconds / math.max(1, _total.inMicroseconds);
  late final _fade = CurvedAnimation(
    parent: _controller,
    curve: Interval(_start, 1, curve: Curves.easeOut),
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Interval(_start, 1, curve: Curves.easeOutBack),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    child: widget.child,
    builder: (context, child) {
      final t = _curve.value;
      return Opacity(
        opacity: _fade.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - t) * widget.offset),
          child: child,
        ),
      );
    },
  );
}

/// Membuat [child] sedikit mengecil saat ditekan lalu memantul kembali,
/// memberi rasa "empuk" pada tombol dan kartu.
class Bouncy extends StatefulWidget {
  const Bouncy({super.key, required this.child, this.onTap, this.scale = .94});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<Bouncy> createState() => _BouncyState();
}

// _pressed menandai sedang ditekan; dipakai untuk mengecilkan skala widget.
class _BouncyState extends State<Bouncy> {
  bool _pressed = false;

  void _set(bool value) {
    if (widget.onTap == null || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => _set(true),
    onTapUp: (_) => _set(false),
    onTapCancel: () => _set(false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: _pressed ? widget.scale : 1,
      duration: Duration(milliseconds: _pressed ? 90 : 320),
      curve: _pressed ? Curves.easeOut : Curves.elasticOut,
      child: widget.child,
    ),
  );
}

/// Nominal Rupiah yang "menghitung naik" dari nilai sebelumnya ke [amount].
class CountUpRupiah extends StatelessWidget {
  const CountUpRupiah({
    super.key,
    required this.amount,
    this.style,
    this.duration = const Duration(milliseconds: 900),
  });
  final int amount;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: amount.toDouble()),
    duration: reduceMotion(context) ? Duration.zero : duration,
    curve: Curves.easeOutCubic,
    builder: (context, value, _) =>
        Text(formatRupiah(value.round()), style: style),
  );
}

/// Maskot Finova "Novi": koin kuning yang tersenyum. Digambar dengan kode
/// (tanpa aset), jadi tajam di semua ukuran. [wave] membuat Novi
/// melambaikan tangan sekali saat muncul.
class FinovaMascot extends StatefulWidget {
  const FinovaMascot({
    super.key,
    this.size = 56,
    this.wave = true,
    this.loop = false,
  });
  final double size;
  final bool wave;

  /// Melambai berulang (lambaian lalu jeda), mis. di onboarding. Animasi
  /// berulang membuat `pumpAndSettle` tidak pernah selesai di test.
  final bool loop;

  @override
  State<FinovaMascot> createState() => _FinovaMascotState();
}

class _FinovaMascotState extends State<FinovaMascot>
    with SingleTickerProviderStateMixin {
  static const _waveDuration = Duration(milliseconds: 1400);
  static const _loopDuration = Duration(milliseconds: 3600);

  late final _controller = AnimationController(
    vsync: this,
    duration: widget.loop ? _loopDuration : _waveDuration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (!widget.wave || reduceMotion(context)) {
      _controller.value = 1;
    } else if (widget.loop) {
      _controller.repeat();
    } else {
      _controller.forward();
    }
  }

  /// Progres lambaian 0..1; saat berulang, sisa putaran adalah jeda diam.
  double get _progress => widget.loop
      ? (_controller.value *
                _loopDuration.inMilliseconds /
                _waveDuration.inMilliseconds)
            .clamp(0.0, 1.0)
      : _controller.value;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Maskot Finova',
    image: true,
    child: AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        size: Size.square(widget.size),
        painter: _MascotPainter(_progress),
      ),
    ),
  );
}

// Painter yang menggambar maskot Novi langsung di Canvas (lingkaran, mata, senyum, tangan).
class _MascotPainter extends CustomPainter {
  _MascotPainter(this.t);

  /// Progres animasi 0..1.
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final center = Offset(s * .5, s * .54);
    final r = s * .36;

    // Bayangan lembut di bawah koin.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(s * .5, s * .95),
        width: r * 1.5,
        height: s * .08,
      ),
      Paint()..color = const Color(0x22151A3D),
    );

    // Lompatan kecil di awal.
    final hop = -s * .06 * Curves.easeOut.transform((1 - (t * 2 - 1).abs()));
    canvas.save();
    canvas.translate(0, hop);

    // Tangan melambai (di belakang badan).
    final waveAngle = -0.9 + 0.5 * _wave(t);
    final arm = Paint()
      ..color = const Color(0xFFF2A900)
      ..strokeWidth = s * .07
      ..strokeCap = StrokeCap.round;
    final shoulder = center + Offset(r * .85, -r * .1);
    final hand = shoulder + Offset.fromDirection(waveAngle, r * .7);
    canvas.drawLine(shoulder, hand, arm);
    canvas.drawCircle(hand, s * .055, Paint()..color = const Color(0xFFFFC83D));
    canvas.drawLine(
      center + Offset(-r * .85, r * .1),
      center + Offset(-r * 1.15, r * .45),
      arm,
    );

    // Badan koin dengan gradasi.
    final body = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.35, -.4),
          colors: [Color(0xFFFFE27A), Color(0xFFFFC83D), Color(0xFFF2A900)],
          stops: [0, .55, 1],
        ).createShader(body),
    );
    canvas.drawCircle(
      center,
      r * .8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * .025
        ..color = const Color(0x55FFFFFF),
    );

    // Mata berkedip sekali di tengah animasi.
    final blink = (t > .55 && t < .65) ? .15 : 1.0;
    final eye = Paint()..color = const Color(0xFF151A3D);
    for (final dx in [-r * .32, r * .32]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: center + Offset(dx, -r * .12),
          width: s * .07,
          height: s * .1 * blink,
        ),
        eye,
      );
    }
    // Pipi merona.
    final cheek = Paint()..color = const Color(0x66FF5FA2);
    for (final dx in [-r * .55, r * .55]) {
      canvas.drawCircle(center + Offset(dx, r * .15), s * .045, cheek);
    }
    // Senyum.
    canvas.drawArc(
      Rect.fromCenter(
        center: center + Offset(0, r * .12),
        width: r * .6,
        height: r * .45,
      ),
      .2,
      2.74,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * .035
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF151A3D),
    );
    // Kilau.
    canvas.drawCircle(
      center + Offset(-r * .5, -r * .55),
      s * .04,
      Paint()..color = const Color(0xCCFFFFFF),
    );
    canvas.restore();
  }

  /// Gelombang lambaian: dua ayunan lalu diam.
  static double _wave(double t) {
    if (t <= 0 || t >= 1) return 0;
    const swings = 2.0;
    final x = t * swings * 2 * math.pi;
    return (1 - t) * math.sin(x);
  }

  @override
  bool shouldRepaint(_MascotPainter old) => old.t != t;
}
