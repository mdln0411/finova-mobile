import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../core/notifications/local_reminder_notifier.dart';
import '../features/auth/application/auth_controller.dart';
import '../features/auth/data/firebase_auth_repository.dart';
import '../features/auth/presentation/widgets/auth_layout.dart';
import '../features/notifications/data/shared_prefs_notice_store.dart';
import '../features/onboarding/data/onboarding_store.dart';
import '../firebase_options.dart';
import 'app.dart';
import 'theme/app_theme.dart';

// Inisialisasi Firebase lalu membuat AuthController (dipanggil sebelum aplikasi tampil).
Future<AuthController> initializeAuthentication() async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  return AuthController(FirebaseAuthRepository());
}

// Versi aman: jika inisialisasi gagal, kembalikan null agar layar 'coba lagi' bisa ditampilkan.
Future<AuthController?> tryInitializeAuthentication() async {
  try {
    return await initializeAuthentication();
  } catch (_) {
    return null;
  }
}

/// Root memiliki controller; FinovaApp hanya memiliki router.
/// Firebase ditunggu sebelum runApp, dengan pemulihan jika inisialisasi gagal.
class FinovaBootstrap extends StatefulWidget {
  const FinovaBootstrap({
    super.key,
    this.initialController,
    this.initialize = initializeAuthentication,
  });
  final AuthController? initialController;
  final Future<AuthController> Function() initialize;
  @override
  State<FinovaBootstrap> createState() => _FinovaBootstrapState();
}

class _FinovaBootstrapState extends State<FinovaBootstrap> {
  /// Satu penjadwal untuk seumur aplikasi (hanya di aplikasi asli, bukan test).
  final _reminders = LocalReminderNotifier();
  final _notices = SharedPrefsNoticeStore();
  final _onboarding = SharedPrefsOnboardingStore();
  late AuthController? _controller = widget.initialController;
  bool _loading = false;

  // Tombol 'Coba lagi': ulangi inisialisasi Firebase dan tampilkan loading selama proses.
  Future<void> _retry() async {
    if (_loading) return;
    setState(() => _loading = true);
    AuthController? controller;
    try {
      controller = await widget.initialize();
    } catch (_) {
      /* Pesan aman ditampilkan di bawah, tanpa konfigurasi mentah. */
    }
    if (!mounted) {
      controller?.dispose();
      return;
    }
    setState(() {
      _controller = controller;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  // Jika controller sudah siap tampilkan FinovaApp, jika belum tampilkan layar error dengan tombol coba lagi.
  @override
  Widget build(BuildContext context) => _controller != null
      ? FinovaApp(
          authController: _controller!,
          reminderNotifier: _reminders,
          approvalAlerts: _reminders,
          noticeStore: _notices,
          onboardingStore: _onboarding,
        )
      : MaterialApp(
          title: 'Finova',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: AuthLayout(
            title: 'Belum dapat terhubung.',
            subtitle:
                'Finova belum dapat menyiapkan layanan akun. '
                'Periksa koneksi internet dan coba kembali.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AuthMessage(
                  message:
                      'Jika kendala berlanjut, hubungi pengelola aplikasi '
                      'untuk memeriksa konfigurasi Firebase pada perangkat ini.',
                ),
                FilledButton(
                  onPressed: _loading ? null : _retry,
                  child: Text(
                    _loading ? 'Menghubungkan…' : 'Coba hubungkan kembali',
                  ),
                ),
              ],
            ),
          ),
        );
}
