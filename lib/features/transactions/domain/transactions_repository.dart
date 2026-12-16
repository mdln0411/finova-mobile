import 'finance_transaction.dart';
import 'transaction_receipt.dart';

abstract interface class TransactionsRepository {
  /// Seluruh transaksi perusahaan, terbaru lebih dulu.
  Stream<List<FinanceTransaction>> watchTransactions(String companyId);

  /// ID dibuat sekali per form agar retry tidak menggandakan transaksi.
  String newTransactionId(String companyId);

  /// Membuat transaksi `pending`. Idempoten untuk ID yang sama.
  /// [receipt] disimpan atomik bersama transaksi bila diisi.
  ///
  /// Mengembalikan `true` bila server sudah menerima, atau `false` bila
  /// transaksi baru tersimpan di perangkat (offline) dan akan dikirim
  /// otomatis saat koneksi kembali.
  Future<bool> create(
    String companyId,
    String id,
    TransactionDraft draft, {
    ReceiptImage? receipt,
  });

  /// Hanya pembuat dan hanya selama `pending` (ditegakkan Rules).
  /// [receipt] mengganti foto bukti; [removeReceipt] menghapus foto lama.
  Future<void> update(
    String companyId,
    String id,
    TransactionDraft draft, {
    ReceiptImage? receipt,
    bool removeReceipt = false,
  });

  /// [hasReceipt] ikut menghapus foto bukti dalam satu batch.
  Future<void> delete(String companyId, String id, {bool hasReceipt = false});

  /// Foto bukti transaksi, atau null bila tidak ada.
  Future<ReceiptImage?> fetchReceipt(String companyId, String id);

  /// Hanya Manager dan hanya transaksi `pending` (ditegakkan Rules).
  Future<void> approve(String companyId, String id);
  Future<void> reject(String companyId, String id, String reason);
}
