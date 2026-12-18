import 'chart_account.dart';

/// Kode 11xx dan 12xx khusus rekening Kas & Bank; dibuat lewat halaman
/// Kas & Bank agar langsung dikenali sebagai sumber dana transaksi.
bool isCashBankCode(String code) => RegExp(r'^1[12][0-9]{2}$').hasMatch(code);

/// Akun posting kustom buatan Manager di bawah kelompok [type].
ChartAccount newPostingAccount({
  required AccountType type,
  required String code,
  required String name,
}) => ChartAccount(
  code: code.trim(),
  name: name.trim(),
  type: type,
  normalBalance: type.normalBalance,
  isPosting: true,
  parentCode: type.groupCode,
);

/// Saran kode bebas untuk [type]: ratusan berikutnya (mis. 4300, 5700),
/// lalu kode bebas terkecil. Null bila seluruh kode kelompok terpakai.
String? suggestAccountCode(Iterable<ChartAccount> accounts, AccountType type) {
  final used = {for (final a in accounts) a.code};
  bool free(String code) => !used.contains(code) && !isCashBankCode(code);
  for (var h = 1; h <= 9; h++) {
    final code = '${type.codePrefix}${h}00';
    if (free(code)) return code;
  }
  for (var n = 1; n <= 999; n++) {
    final code = '${type.codePrefix}${n.toString().padLeft(3, '0')}';
    if (free(code)) return code;
  }
  return null;
}

/// Validasi akun kustom terhadap daftar akun yang sudah ada.
/// Null bila valid; selain itu pesan galat untuk pengguna.
String? validateCustomAccount(
  ChartAccount account,
  Iterable<ChartAccount> existing,
) {
  final error = account.validate();
  if (error != null) return error;
  if (isCashBankCode(account.code)) {
    return 'Kode 11xx dan 12xx khusus rekening. Tambahkan lewat menu Kas & Bank.';
  }
  if (existing.any((a) => a.code == account.code)) {
    return 'Kode akun ${account.code} sudah dipakai.';
  }
  final group = existing.where((a) => a.code == account.type.groupCode);
  if (group.isEmpty || group.first.isPosting || !group.first.isActive) {
    return 'Kelompok ${account.type.label} (${account.type.groupCode}) belum '
        'tersedia. Siapkan kategori default terlebih dahulu.';
  }
  final name = account.name.toLowerCase();
  if (existing.any(
    (a) => a.type == account.type && a.name.toLowerCase() == name,
  )) {
    return 'Nama "${account.name}" sudah ada pada kelompok ${account.type.label}.';
  }
  return null;
}
