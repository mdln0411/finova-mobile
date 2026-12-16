import 'chart_account.dart';

/// Jenis rekening Kas/Bank. Kode mengikuti klasifikasi [isCashBankAccount]:
/// 11xx untuk kas tunai, 12xx untuk rekening bank dan e-wallet.
enum CashBankKind {
  cash('Kas tunai', '11'),
  bank('Bank / e-wallet', '12');

  const CashBankKind(this.label, this.codePrefix);
  final String label;
  final String codePrefix;
}

/// Kode bebas berikutnya untuk [kind] (mis. 1101, 1102, ...), atau null bila
/// kode 01–99 sudah terpakai semua. Kode xx00 dibiarkan untuk akun default.
String? nextCashBankCode(Iterable<ChartAccount> accounts, CashBankKind kind) {
  final used = {for (final a in accounts) a.code};
  for (var i = 1; i <= 99; i++) {
    final code = '${kind.codePrefix}${i.toString().padLeft(2, '0')}';
    if (!used.contains(code)) return code;
  }
  return null;
}

/// Akun posting Aset baru untuk rekening kas/bank kustom.
ChartAccount newCashBankAccount({required String code, required String name}) =>
    ChartAccount(
      code: code,
      name: name.trim(),
      type: AccountType.asset,
      normalBalance: AccountType.asset.normalBalance,
      isPosting: true,
      parentCode: AccountType.asset.groupCode,
    );
