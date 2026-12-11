import 'package:flutter/material.dart';

/// Ikon konsep keuangan Finova. Satu sumber agar setiap konsep tampil dengan
/// ikon yang sama di semua halaman (menu, dashboard, daftar, form, detail).
///
/// Pakai ikon bergambar yang menggambarkan maknanya, bukan panah, dan selalu
/// varian `_rounded` (solid).
abstract final class AppIcons {
  /// Pemasukan: celengan, uang yang masuk dan tersimpan.
  static const income = Icons.savings_rounded;

  /// Pengeluaran: tas belanja, uang yang dibelanjakan.
  static const expense = Icons.shopping_bag_rounded;

  /// Piutang: faktur bertanda harga yang ditagihkan ke pelanggan.
  static const receivable = Icons.request_quote_rounded;

  /// Utang: kartu kredit, kewajiban yang harus dibayar ke pemasok.
  static const payable = Icons.credit_card_rounded;

  /// Transaksi: mesin kasir.
  static const transactions = Icons.point_of_sale_rounded;

  /// Arus kas: pertukaran mata uang.
  static const cashFlow = Icons.currency_exchange_rounded;

  /// Laba rugi: koin uang.
  static const profitLoss = Icons.monetization_on_rounded;

  /// Cost center: ruang kerja/divisi.
  static const costCenter = Icons.workspaces_rounded;

  /// Foto bukti transaksi.
  static const receipt = Icons.receipt_rounded;

  /// Pengingat jatuh tempo.
  static const reminder = Icons.notifications_active_rounded;
}
