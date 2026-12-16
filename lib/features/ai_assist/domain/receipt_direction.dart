import '../../transactions/domain/finance_transaction.dart';
import 'receipt_parser.dart';

/// Tebakan jenis transaksi dari isi struk beserta alasannya.
class ReceiptDirection {
  const ReceiptDirection(this.type, this.reason);
  final TransactionType type;

  /// Alasan singkat untuk ditampilkan, mis. "struk diterbitkan CV Sinar".
  final String reason;

  /// Menebak apakah struk ini pemasukan atau pengeluaran perusahaan.
  ///
  /// Urutan bukti:
  /// 1. Nama perusahaan sendiri: penerbit struk = pemasukan, pihak yang
  ///    ditagih = pengeluaran. Ini bukti paling kuat.
  /// 2. Kata kunci jenis dokumen ("nota penjualan" vs "kasir", "kembali").
  ///
  /// Null bila buktinya tidak ada atau saling bertentangan: pengguna yang
  /// memilih sendiri.
  static ReceiptDirection? detect(
    ParsedReceipt receipt, {
    String companyName = '',
  }) {
    final company = _normalize(companyName);
    if (company.length >= 3) {
      final header = ReceiptParser.withoutPromotions(receipt.rawText)
          .split(RegExp(r'\r?\n'))
          .where((line) => line.trim().isNotEmpty)
          .take(4)
          .map(_normalize);
      final customer = _normalize(receipt.customer ?? '');
      if (customer.contains(company)) {
        return ReceiptDirection(
          TransactionType.expense,
          'struk ditujukan ke ${companyName.trim()}',
        );
      }
      if (header.any((line) => line.contains(company))) {
        return ReceiptDirection(
          TransactionType.income,
          'struk diterbitkan ${companyName.trim()}',
        );
      }
    }

    final text = receipt.rawText.toLowerCase();
    final income = _incomeCue.firstMatch(text);
    final expense = _expenseCue.firstMatch(text);
    if (income != null && expense == null) {
      return ReceiptDirection(
        TransactionType.income,
        'struk berisi "${income.group(0)!.trim()}"',
      );
    }
    if (expense != null && income == null) {
      return ReceiptDirection(
        TransactionType.expense,
        'struk berisi "${expense.group(0)!.trim()}"',
      );
    }
    return null;
  }

  /// Dokumen yang diterbitkan penjual kepada pembeli: bila perusahaan yang
  /// memotretnya, kemungkinan besar ini penjualan perusahaan.
  static final _incomeCue = RegExp(
    r'(nota|faktur|invoice|bukti)\s+penjualan|sales\s+(invoice|receipt)|'
    r'bukti\s+penerimaan|tanda\s+terima\s+pembayaran',
  );

  /// Ciri struk belanja dari kasir toko/SPBU, dan dokumen pembelian.
  static final _expenseCue = RegExp(
    r'(nota|faktur|bukti)\s+pembelian|purchase\s+order|struk\s+belanja|'
    r'\bkasir\b|\bcashier\b|\bkembali(an)?\b|\bspbu\b',
  );

  /// Huruf kecil tanpa bentuk badan usaha dan tanda baca, agar "PT. Maju
  /// Bersama" cocok dengan "MAJU BERSAMA".
  static String _normalize(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'\b(pt|cv|ud|tbk|pd|koperasi)\b\.?'), ' ')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}
