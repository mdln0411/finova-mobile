import 'package:finova/features/ai_assist/domain/receipt_direction.dart';
import 'package:finova/features/ai_assist/domain/receipt_parser.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:flutter_test/flutter_test.dart';

ReceiptDirection? _detect(String text, {String company = ''}) =>
    ReceiptDirection.detect(ReceiptParser.parse(text), companyName: company);

void main() {
  test('Struk kasir minimarket: pengeluaran', () {
    final result = _detect('''
INDOMARET
12/11/2026 14:32 KASIR: RINA
PULPEN           7.000
TOTAL            7.000
TUNAI           10.000
KEMBALI          3.000
''');
    expect(result?.type, TransactionType.expense);
  });

  test('Nota penjualan: pemasukan', () {
    final result = _detect('''
CV SINAR KRIYA
NOTA PENJUALAN
Pelanggan: Toko Rahayu
TOTAL PENJUALAN   Rp 1.450.000
''');
    expect(result?.type, TransactionType.income);
  });

  test('Penerbit struk = perusahaan sendiri: pemasukan, walau ada kasir', () {
    final result = _detect('''
CV. SINAR KRIYA
Kasir: Budi
Kerajinan rotan   250.000
TOTAL             250.000
''', company: 'CV Sinar Kriya');
    expect(result?.type, TransactionType.income);
    expect(result?.reason, 'struk diterbitkan CV Sinar Kriya');
  });

  test('Kwitansi ditujukan ke perusahaan sendiri: pengeluaran', () {
    final result = _detect('''
KWITANSI
Sudah terima dari: PT Maju Bersama
Untuk pembayaran: Sewa ruko Desember
Jumlah Rp 5.000.000
''', company: 'PT. Maju Bersama');
    expect(result?.type, TransactionType.expense);
  });

  test('Tanpa bukti atau bertentangan: tidak menebak', () {
    expect(_detect('TOTAL 50.000'), isNull);
    expect(_detect('NOTA PENJUALAN\nKasir: Rina\nTOTAL 50.000'), isNull);
  });
}
