import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/motion.dart';

/// Dua layar pembuka sebelum login: masalah pembukuan manual, lalu cara
/// Finova (dan Novi) membantunya. Ditampilkan sekali per perangkat.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, required this.onDone});

  /// Dipanggil saat pengguna menekan "Mulai" atau "Lewati".
  final VoidCallback onDone;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

// State onboarding: PageController untuk geser halaman dan AnimationController untuk hiasan bergerak.
class _OnboardingPageState extends State<OnboardingPage>
    with SingleTickerProviderStateMixin {
  static const _pageCount = 2;

  final _pages = PageController();

  /// Satu jam bersama untuk semua hiasan yang melayang.
  late final _ambient = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  int _page = 0;

  // Animasi hiasan hanya berjalan jika pengguna tidak mematikan animasi.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _ambient.stop();
    } else if (!_ambient.isAnimating) {
      _ambient.repeat();
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    _ambient.dispose();
    super.dispose();
  }

  bool get _isLast => _page == _pageCount - 1;

  // Tombol Lanjut: pindah ke halaman berikutnya, atau selesai jika sudah di halaman terakhir.
  void _next() {
    HapticFeedback.selectionClick();
    if (_isLast) {
      widget.onDone();
      return;
    }
    _pages.nextPage(
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeOutCubic,
    );
  }

  // Susunan: latar animasi, logo + tombol Lewati, PageView dua slide, titik indikator, dan tombol Lanjut/Mulai.
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    body: Stack(
      children: [
        // Gumpalan warna lembut di latar, ikut bergeser pelan.
        _Backdrop(animation: _ambient, page: _page),
        SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
                child: Row(
                  children: [
                    // Ditulis tanpa skala teks: logo, bukan bacaan.
                    ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: AppColors.heroGradient.createShader,
                      child: const Text(
                        'finova',
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1,
                        ),
                      ),
                    ),
                    const Spacer(),
                    AnimatedOpacity(
                      opacity: _isLast ? 0 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: TextButton(
                        key: const ValueKey('onboarding-skip'),
                        onPressed: _isLast ? null : widget.onDone,
                        child: const Text('Lewati'),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (page) => setState(() => _page = page),
                  children: [
                    _OnboardingSlide(
                      key: const ValueKey('onboarding-1'),
                      illustration: _ProblemIllustration(animation: _ambient),
                      eyebrow: 'Kenal rasanya?',
                      title: 'Struk menumpuk,\nlaporan tak kunjung beres',
                      body:
                          'Mencatat satu per satu, menghitung ulang, lalu '
                          'menunggu tanda tangan. Pembukuan manual menyita '
                          'waktu dan mudah salah.',
                    ),
                    _OnboardingSlide(
                      key: const ValueKey('onboarding-2'),
                      illustration: _SolutionIllustration(animation: _ambient),
                      eyebrow: 'Kenalan dengan Novi',
                      title: 'Foto struknya,\nbiar Novi yang mencatat',
                      body:
                          'AI membaca nominal, tanggal, dan kategori dari '
                          'struk. Manager tinggal menyetujui, laporan '
                          'keuangan langsung rapi.',
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: Row(
                  children: [
                    _PageDots(count: _pageCount, current: _page),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          key: const ValueKey('onboarding-next'),
                          onPressed: _next,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 56),
                            padding: const EdgeInsets.symmetric(horizontal: 26),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  _isLast ? 'Mulai sekarang' : 'Lanjut',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                _isLast
                                    ? Icons.rocket_launch_rounded
                                    : Icons.arrow_forward_rounded,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Satu layar: ilustrasi di atas, teks di bawah.
class _OnboardingSlide extends StatelessWidget {
  const _OnboardingSlide({
    super.key,
    required this.illustration,
    required this.eyebrow,
    required this.title,
    required this.body,
  });
  final Widget illustration;
  final String eyebrow;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 3, child: Center(child: illustration)),
        // Di layar pendek atau teks besar, teks bisa digulir alih-alih
        // terpotong; ilustrasi tetap kebagian ruang.
        Flexible(
          flex: 2,
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _text(),
            ),
          ),
        ),
      ],
    ),
  );

  // Judul dan deskripsi slide.
  List<Widget> _text() => [
    FadeSlideIn(
      delay: const Duration(milliseconds: 120),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.soft(AppColors.primary, .12),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          eyebrow,
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
      ),
    ),
    const SizedBox(height: 12),
    FadeSlideIn(
      delay: const Duration(milliseconds: 200),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.text,
          fontSize: 27,
          height: 1.15,
          fontWeight: FontWeight.w900,
          letterSpacing: -.6,
        ),
      ),
    ),
    const SizedBox(height: 12),
    FadeSlideIn(
      delay: const Duration(milliseconds: 280),
      child: Text(
        body,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 15,
          height: 1.5,
        ),
      ),
    ),
    const SizedBox(height: 12),
  ];
}

// ------------------------------------------------------------ ilustrasi

/// Layar 1: foto akuntan dengan tumpukan struk, Novi mengintip di pojok.
class _ProblemIllustration extends StatelessWidget {
  const _ProblemIllustration({required this.animation});
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = math.min(box.maxWidth, 380.0);
      final h = math.min(box.maxHeight, w * 1.02);
      final photoW = w * .8;
      final photoH = math.min(photoW * .82, h * .78);
      return SizedBox(
        width: w,
        height: h,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Positioned(
              top: h * .02,
              right: w * .02,
              child: _Blob(size: w * .42, color: AppColors.yellow),
            ),
            Positioned(
              bottom: h * .04,
              left: w * .0,
              child: _Blob(size: w * .34, color: AppColors.pink),
            ),
            FadeSlideIn(
              child: Transform.rotate(
                angle: -.045,
                child: Container(
                  width: photoW,
                  height: photoH,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(30),
                    boxShadow: softShadow(AppColors.text),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          'assets/images/onboarding_struk.jpg',
                          fit: BoxFit.cover,
                          semanticLabel:
                              'Akuntan menghitung tumpukan struk dengan '
                              'kalkulator',
                        ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x00151A3D), Color(0x55151A3D)],
                              stops: [.55, 1],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: h * .06,
              left: 0,
              child: _Floaty(
                animation: animation,
                phase: .1,
                child: const _Badge(
                  icon: Icons.receipt_long_rounded,
                  label: '128 struk',
                  color: AppColors.pink,
                ),
              ),
            ),
            Positioned(
              top: h * .38,
              right: -4,
              child: _Floaty(
                animation: animation,
                phase: .45,
                child: const _Badge(
                  icon: Icons.schedule_rounded,
                  label: 'Lembur lagi',
                  color: AppColors.orange,
                ),
              ),
            ),
            Positioned(
              top: h * .0,
              right: w * .16,
              child: _Floaty(
                animation: animation,
                phase: .7,
                amplitude: 8,
                child: _Coin(size: w * .1),
              ),
            ),
            Positioned(
              bottom: h * .2,
              left: w * .04,
              child: _Floaty(
                animation: animation,
                phase: .3,
                amplitude: 5,
                child: _Coin(size: w * .07),
              ),
            ),
            Positioned(
              right: w * .02,
              bottom: -h * .02,
              child: _Floaty(
                animation: animation,
                phase: .2,
                amplitude: 7,
                tilt: .06,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const _SpeechBubble(text: 'Sini, aku bantu!'),
                    const SizedBox(height: 4),
                    FinovaMascot(size: w * .26, loop: true),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Layar 2: kartu hasil baca struk, Novi melambai di atasnya.
class _SolutionIllustration extends StatelessWidget {
  const _SolutionIllustration({required this.animation});
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = math.min(box.maxWidth, 380.0);
      final h = math.min(box.maxHeight, w * 1.02);
      final cardW = w * .76;
      return SizedBox(
        width: w,
        height: h,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Positioned(
              top: h * .04,
              left: w * .02,
              child: _Blob(size: w * .4, color: AppColors.mint),
            ),
            Positioned(
              bottom: h * .02,
              right: w * .0,
              child: _Blob(size: w * .44, color: AppColors.purple),
            ),
            FadeSlideIn(
              child: Transform.rotate(
                angle: .03,
                // Diperkecil utuh bila ruang tinggi tidak cukup.
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: h * .92),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _ScanCard(width: cardW, animation: animation),
                  ),
                ),
              ),
            ),
            Positioned(
              // PageView memotong isi di luar halaman: Novi tetap di dalam.
              top: 0,
              right: -w * .03,
              child: _Floaty(
                animation: animation,
                phase: .55,
                amplitude: 9,
                tilt: .08,
                child: FinovaMascot(size: w * .3, loop: true),
              ),
            ),
            Positioned(
              top: h * .5,
              right: -8,
              child: _Floaty(
                animation: animation,
                phase: .15,
                child: const _Badge(
                  icon: Icons.auto_awesome_rounded,
                  label: 'Diisi AI',
                  color: AppColors.purple,
                ),
              ),
            ),
            Positioned(
              bottom: -h * .01,
              left: w * .04,
              child: _Floaty(
                animation: animation,
                phase: .4,
                child: const _Badge(
                  icon: Icons.verified_rounded,
                  label: 'Disetujui Manager',
                  color: AppColors.mint,
                ),
              ),
            ),
            Positioned(
              top: h * .5,
              left: -6,
              child: _Floaty(
                animation: animation,
                phase: .8,
                amplitude: 6,
                child: _Coin(size: w * .09),
              ),
            ),
            for (final (dx, dy, phase) in const [
              (.12, .36, .0),
              (.92, .4, .33),
              (.5, .02, .66),
            ])
              Positioned(
                left: w * dx,
                top: h * dy,
                child: _Twinkle(animation: animation, phase: phase),
              ),
          ],
        ),
      );
    },
  );
}

/// Kartu tiruan hasil OCR: struk kecil yang dipindai garis bergerak, lalu
/// isian yang sudah terisi otomatis.
class _ScanCard extends StatelessWidget {
  const _ScanCard({required this.width, required this.animation});
  final double width;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(28),
      boxShadow: softShadow(AppColors.primary),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: AppColors.heroGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.document_scanner_rounded,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Struk terbaca',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
            ),
            // Pojok kanan dibiarkan kosong: tempat Novi bertengger.
            SizedBox(width: width * .18),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _MiniReceipt(width: width * .3, animation: animation),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Field(label: 'Nominal', value: 'Rp64.900', strong: true),
                  _Field(label: 'Tanggal', value: '12 Nov 2026'),
                  _Field(label: 'Pihak', value: 'Indomaret'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.soft(AppColors.purple, .12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 14,
                color: AppColors.purple,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Kategori: ATK kantor · 82%',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.purple,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// Gambar struk mini dengan garis pindai yang bergerak naik-turun.
class _MiniReceipt extends StatelessWidget {
  const _MiniReceipt({required this.width, required this.animation});
  final double width;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final height = width * 1.35;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final f in const [.7, .9, .5, .8, .6, .95])
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      width: (width - 16) * f,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
            // Garis pindai yang naik-turun.
            AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final t = (math.sin(animation.value * 4 * math.pi) + 1) / 2;
                return Positioned(
                  left: 0,
                  right: 0,
                  top: t * (height - 6),
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: .5),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// Satu isian tiruan (label + nilai) di kartu hasil OCR.
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, this.strong = false});
  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
        ),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: strong ? 17 : 13,
            fontWeight: strong ? FontWeight.w900 : FontWeight.w700,
            color: AppColors.text,
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------- hiasan kecil

/// Mengapungkan [child] naik-turun (dan sedikit bergoyang) mengikuti
/// [animation]; [phase] menggeser waktunya agar tiap hiasan tidak serempak.
class _Floaty extends StatelessWidget {
  const _Floaty({
    required this.animation,
    required this.child,
    this.phase = 0,
    this.amplitude = 6,
    this.tilt = .03,
  });
  final Animation<double> animation;
  final Widget child;
  final double phase;
  final double amplitude;
  final double tilt;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final a = (animation.value + phase) * 2 * math.pi;
      return Transform.translate(
        offset: Offset(0, math.sin(a * 2) * amplitude),
        child: Transform.rotate(angle: math.sin(a) * tilt, child: child),
      );
    },
  );
}

// Lencana kecil berikon sebagai hiasan ilustrasi.
class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.color});
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(99),
      boxShadow: softShadow(color),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Icon(icon, size: 14, color: Colors.white),
        ),
        const SizedBox(width: 7),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
          ),
        ),
      ],
    ),
  );
}

// Gelembung ucapan Novi.
class _SpeechBubble extends StatelessWidget {
  const _SpeechBubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: AppColors.text,
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(16),
        topRight: Radius.circular(16),
        bottomLeft: Radius.circular(16),
        bottomRight: Radius.circular(4),
      ),
      boxShadow: softShadow(AppColors.text),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// Koin "Rp" kecil, saudara Novi.
class _Coin extends StatelessWidget {
  const _Coin({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const RadialGradient(
        center: Alignment(-.35, -.4),
        colors: [Color(0xFFFFE27A), AppColors.yellow, Color(0xFFF2A900)],
      ),
      boxShadow: softShadow(AppColors.orange),
    ),
    child: Text(
      'Rp',
      style: TextStyle(
        fontSize: size * .34,
        fontWeight: FontWeight.w900,
        color: const Color(0xFFB27500),
      ),
    ),
  );
}

/// Kilau bintang yang membesar-mengecil.
class _Twinkle extends StatelessWidget {
  const _Twinkle({required this.animation, required this.phase});
  final Animation<double> animation;
  final double phase;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final t = (math.sin((animation.value + phase) * 6 * math.pi) + 1) / 2;
      return Opacity(
        opacity: .35 + .65 * t,
        child: Transform.scale(
          scale: .6 + .5 * t,
          child: const Icon(
            Icons.auto_awesome,
            size: 18,
            color: AppColors.yellow,
          ),
        ),
      );
    },
  );
}

// Lingkaran warna lembut sebagai hiasan.
class _Blob extends StatelessWidget {
  const _Blob({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: RadialGradient(
        colors: [color.withValues(alpha: .35), color.withValues(alpha: 0)],
      ),
    ),
  );
}

/// Latar: dua lingkaran warna besar yang bergeser pelan, warnanya
/// mengikuti layar yang aktif.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.animation, required this.page});
  final Animation<double> animation;
  final int page;

  @override
  Widget build(BuildContext context) {
    final first = page == 0 ? AppColors.pink : AppColors.mint;
    final second = page == 0 ? AppColors.yellow : AppColors.primary;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final a = animation.value * 2 * math.pi;
        return Stack(
          children: [
            Positioned(
              top: -120 + math.sin(a) * 18,
              right: -90 + math.cos(a) * 14,
              child: _GlowCircle(color: second, size: 320),
            ),
            Positioned(
              bottom: 60 + math.cos(a) * 16,
              left: -140 + math.sin(a) * 12,
              child: _GlowCircle(color: first, size: 300),
            ),
          ],
        );
      },
    );
  }
}

// Lingkaran latar yang warnanya berganti halus mengikuti slide aktif.
class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
    tween: ColorTween(end: color),
    duration: const Duration(milliseconds: 600),
    builder: (context, value, _) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            (value ?? color).withValues(alpha: .22),
            (value ?? color).withValues(alpha: 0),
          ],
        ),
      ),
    ),
  );
}

// Titik indikator halaman (slide ke berapa).
class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.current});
  final int count;
  final int current;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < count; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.only(right: 6),
          width: i == current ? 26 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: i == current ? AppColors.primary : AppColors.border,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
    ],
  );
}
