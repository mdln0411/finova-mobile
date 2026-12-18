import 'package:flutter/material.dart';

import '../../core/constants/app_icons.dart';

/// Metadata navigasi bersama; setiap modul tetap memiliki halaman sendiri.
// Daftar menu aplikasi: tiap item punya path URL, label, deskripsi, dan ikon.
enum AppDestination {
  dashboard(
    '/',
    'Beranda',
    'Ringkasan keuangan perusahaan Anda.',
    Icons.space_dashboard_rounded,
  ),
  transactions(
    '/transactions',
    'Transaksi',
    'Catat dan pantau pemasukan serta pengeluaran perusahaan.',
    AppIcons.transactions,
  ),
  approvals(
    '/approvals',
    'Persetujuan',
    'Tinjau pengajuan transaksi sebelum masuk ke ledger.',
    Icons.fact_check_rounded,
  ),
  ledger(
    '/ledger',
    'Buku Besar',
    'Mutasi dan saldo per akun dari transaksi yang disetujui.',
    Icons.menu_book_rounded,
  ),
  receivables(
    '/receivables',
    'Piutang',
    'Pantau tagihan pelanggan dan jadwal penerimaannya.',
    AppIcons.receivable,
  ),
  payables(
    '/payables',
    'Utang',
    'Kelola kewajiban pembayaran kepada pemasok.',
    AppIcons.payable,
  ),
  accounts(
    '/accounts',
    'Kas & Bank',
    'Lihat rekening dan kas operasional perusahaan.',
    Icons.account_balance_wallet_rounded,
  ),
  categories(
    '/categories',
    'Kategori Akun',
    'Daftar akun pembukuan perusahaan (Chart of Accounts).',
    Icons.account_tree_rounded,
  ),
  costCenters(
    '/cost-centers',
    'Cost Center',
    'Kelompokkan transaksi per divisi, proyek, atau cabang.',
    AppIcons.costCenter,
  ),
  reports(
    '/reports',
    'Laporan',
    'Tinjau arus kas dan laporan keuangan sederhana.',
    Icons.insert_chart_rounded,
  ),
  settings(
    '/settings',
    'Pengaturan',
    'Kelola preferensi aplikasi dan profil perusahaan.',
    Icons.tune_rounded,
  );

  const AppDestination(this.path, this.label, this.description, this.icon);
  final String path;
  final String label;
  final String description;
  final IconData icon;
}
