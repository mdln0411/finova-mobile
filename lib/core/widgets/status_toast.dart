import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_colors.dart';

/// Lama toast tampil sebelum hilang otomatis.
const statusToastDuration = Duration(seconds: 3);

/// Toast yang sedang tampil; toast baru menggantikannya.
OverlayEntry? _current;

/// Notifikasi singkat yang melayang dari atas layar, mis. setelah transaksi
/// disetujui. Hilang sendiri setelah [statusToastDuration]; dapat ditutup
/// lebih awal lewat tombol ✕ atau digeser ke atas.
void showStatusToast(
  BuildContext context, {
  required String title,
  required String message,
  bool success = true,
  IconData? icon,
}) {
  HapticFeedback.mediumImpact();
  // Toast ditampilkan lewat Overlay agar melayang di atas semua halaman.
  final overlay = Overlay.of(context, rootOverlay: true);
  if (_current?.mounted ?? false) _current!.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _StatusToast(
      key: ValueKey('status-toast-$title'),
      title: title,
      message: message,
      success: success,
      icon: icon,
      onClosed: () {
        if (entry.mounted) entry.remove();
        if (identical(_current, entry)) _current = null;
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
}

class _StatusToast extends StatefulWidget {
  const _StatusToast({
    super.key,
    required this.title,
    required this.message,
    required this.success,
    required this.onClosed,
    this.icon,
  });
  final String title;
  final String message;
  final bool success;
  final IconData? icon;
  final VoidCallback onClosed;

  @override
  State<_StatusToast> createState() => _StatusToastState();
}

// State toast: animasi masuk/keluar dan timer tutup otomatis.
class _StatusToastState extends State<_StatusToast>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final _slide = Tween(begin: const Offset(0, -1.4), end: Offset.zero)
      .animate(
        CurvedAnimation(
          parent: _motion,
          curve: Curves.easeOutBack,
          reverseCurve: Curves.easeIn,
        ),
      );
  late final _fade = CurvedAnimation(
    parent: _motion,
    curve: const Interval(0, .5),
  );
  late final _pop = CurvedAnimation(
    parent: _motion,
    curve: const Interval(.35, 1, curve: Curves.elasticOut),
  );
  Timer? _timer;
  bool _closing = false;

  // Mainkan animasi masuk lalu jadwalkan tutup otomatis.
  @override
  void initState() {
    super.initState();
    _motion.forward();
    _timer = Timer(statusToastDuration, _close);
  }

  // Menutup toast: jalankan animasi keluar lalu hapus dari Overlay.
  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    await _motion.reverse();
    widget.onClosed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.success
        ? const [AppColors.mint, Color(0xFF0E9F84)]
        : const [AppColors.pink, Color(0xFFE11D74)];
    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: SlideTransition(
            position: _slide,
            child: FadeTransition(
              opacity: _fade,
              child: GestureDetector(
                // Geser ke atas untuk menutup.
                onVerticalDragEnd: (details) {
                  if ((details.primaryVelocity ?? 0) < -150) _close();
                },
                child: Semantics(
                  liveRegion: true,
                  container: true,
                  child: Material(
                    type: MaterialType.transparency,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: _card(colors),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Isi kartu toast: ikon status, judul, pesan, dan tombol tutup.
  Widget _card(List<Color> colors) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: Colors.white.withValues(alpha: .28)),
      boxShadow: [
        BoxShadow(
          color: colors.first.withValues(alpha: .45),
          blurRadius: 28,
          offset: const Offset(0, 12),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: .08),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Stack(
      children: [
        // Kilau dekoratif agar tidak terlihat datar.
        const Positioned(
          right: -28,
          top: -36,
          child: _Glow(size: 110, alpha: .16),
        ),
        const Positioned(
          right: 46,
          bottom: -30,
          child: _Glow(size: 60, alpha: .10),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
          child: Row(
            children: [
              ScaleTransition(
                scale: _pop,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .45),
                      width: 4,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  ),
                  child: Icon(
                    widget.icon ??
                        (widget.success
                            ? Icons.check_rounded
                            : Icons.close_rounded),
                    size: 26,
                    color: colors.last,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: .1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.message,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .92),
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tutup',
                onPressed: _close,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: .2),
                  minimumSize: const Size(32, 32),
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(Icons.close, size: 18, color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// Lingkaran bercahaya sebagai hiasan di kartu toast.
class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.alpha});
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
