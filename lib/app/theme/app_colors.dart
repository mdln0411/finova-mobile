import 'package:flutter/material.dart';

/// Palet Finova bergaya playful: biru cerah sebagai warna utama, ditemani
/// ungu, kuning, pink, mint, dan oranye untuk aksen yang ceria.
abstract final class AppColors {
  // Warna aksen utama yang dipakai di seluruh aplikasi.
  static const primary = Color(0xFF3B5BFD);
  static const primaryDeep = Color(0xFF2236C9);
  static const purple = Color(0xFF8B5CF6);
  static const yellow = Color(0xFFFFC83D);
  static const pink = Color(0xFFFF5FA2);
  static const mint = Color(0xFF22C59B);
  static const orange = Color(0xFFFF8A3D);
  static const sky = Color(0xFF38BDF8);

  /// Latar halaman: putih dengan sedikit rona lavender.
  static const background = Color(0xFFF5F6FF);
  static const surface = Color(0xFFF1F3FE);
  // Warna teks utama, teks sekunder (muted), dan garis tepi.
  static const text = Color(0xFF151A3D);
  static const muted = Color(0xFF6B7194);
  static const border = Color(0xFFE3E6F8);

  /// Gradasi utama untuk kartu pahlawan (saldo, header).
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF4F7BFF), primary, purple],
    stops: [0, .5, 1],
  );

  /// Warna lembut (pastel) dari [color] untuk latar ikon atau kartu.
  static Color soft(Color color, [double alpha = .14]) =>
      color.withValues(alpha: alpha);
}

/// Bayangan berwarna yang lembut, memberi kesan kartu "melayang".
List<BoxShadow> softShadow([Color color = AppColors.primary]) => [
  BoxShadow(
    color: color.withValues(alpha: .10),
    blurRadius: 24,
    offset: const Offset(0, 10),
  ),
  BoxShadow(
    color: color.withValues(alpha: .05),
    blurRadius: 4,
    offset: const Offset(0, 1),
  ),
];
