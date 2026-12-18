import '../../../core/utils/date_format.dart' show formatShortDate;
import '../../../core/utils/rupiah.dart';
import 'finance_transaction.dart';

/// Saldo Kas/Bank tidak boleh minus pada tanggal mana pun. Utang tetap boleh
/// dicatat: pencatatan utang/piutang tidak menyentuh Kas/Bank; hanya
/// pembayarannya (transaksi Pengeluaran) yang mengurangi saldo.
abstract final class CashBalance {
  /// Urutan sama dengan ledger: tanggal, waktu dibuat, lalu ID.
  static int _compare(
    DateTime aDate,
    DateTime aCreated,
    String aId,
    DateTime bDate,
    DateTime bCreated,
    String bId,
  ) {
    final byDate = dateOnly(aDate).compareTo(dateOnly(bDate));
    if (byDate != 0) return byDate;
    final byCreated = aCreated.compareTo(bCreated);
    return byCreated != 0 ? byCreated : aId.compareTo(bId);
  }

  /// Nominal terbesar yang dapat dikeluarkan dari [cashAccountId] untuk
  /// pengeluaran bertanggal [date] tanpa membuat saldo minus, baik pada
  /// tanggal itu maupun sesudahnya. Hanya transaksi `approved` yang dihitung;
  /// transaksi [id] sendiri diabaikan (mis. saat diedit atau disetujui).
  static int available(
    Iterable<FinanceTransaction> transactions, {
    required String cashAccountId,
    required DateTime date,
    required DateTime createdAt,
    required String id,
  }) {
    final lines =
        transactions
            .where(
              (tx) =>
                  tx.id != id &&
                  tx.status == TransactionStatus.approved &&
                  tx.cashAccountId == cashAccountId,
            )
            .toList()
          ..sort(
            (a, b) =>
                _compare(a.date, a.createdAt, a.id, b.date, b.createdAt, b.id),
          );
    var balance = 0;
    int? lowest;
    for (final tx in lines) {
      final after =
          _compare(tx.date, tx.createdAt, tx.id, date, createdAt, id) > 0;
      // Saldo tepat sebelum pengeluaran disisipkan ikut menjadi batas.
      if (after) lowest ??= balance;
      balance += tx.type == TransactionType.income ? tx.amount : -tx.amount;
      if (after && balance < lowest!) lowest = balance;
    }
    final limit = lowest ?? balance;
    return limit < 0 ? 0 : limit;
  }

  /// Pesan galat bila pengeluaran membuat saldo minus; null bila aman atau
  /// bukan pengeluaran.
  static String? shortfall(
    Iterable<FinanceTransaction> transactions, {
    required TransactionType type,
    required int amount,
    required String cashAccountId,
    required DateTime date,
    required DateTime createdAt,
    required String id,
  }) {
    if (type != TransactionType.expense) return null;
    final limit = available(
      transactions,
      cashAccountId: cashAccountId,
      date: date,
      createdAt: createdAt,
      id: id,
    );
    if (amount <= limit) return null;
    return 'Saldo Kas/Bank $cashAccountId tidak cukup: tersedia '
        '${formatRupiah(limit)} per ${formatShortDate(date)}, pengeluaran '
        '${formatRupiah(amount)}. Saldo tidak boleh minus; setujui pemasukan '
        'lebih dulu atau pakai rekening lain.';
  }

  /// Pemeriksaan untuk transaksi yang sudah ada (mis. saat disetujui).
  static String? shortfallOf(
    FinanceTransaction tx,
    Iterable<FinanceTransaction> transactions,
  ) => shortfall(
    transactions,
    type: tx.type,
    amount: tx.amount,
    cashAccountId: tx.cashAccountId,
    date: tx.date,
    createdAt: tx.createdAt,
    id: tx.id,
  );
}
