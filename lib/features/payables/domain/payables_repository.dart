import '../../transactions/domain/bill.dart';
import '../../transactions/domain/finance_transaction.dart';
import '../../transactions/domain/transaction_receipt.dart';
import 'payable.dart';

abstract interface class PayablesRepository {
  Stream<List<Payable>> watchPayables(String companyId);

  /// Transaksi pengeluaran yang tertaut ke utang (`payableId`).
  /// Pelunasan dihitung dengan [Bill.settlement].
  Stream<List<FinanceTransaction>> watchPayments(String companyId);
  String newPayableId(String companyId);

  /// Field yang disimpan: isian pembuat dari [payable]; status dan
  /// metadata ditetapkan repository.
  /// [receipt] (foto nota, tanpa OCR) disimpan atomik bersama utang.
  Future<void> create(String companyId, Payable payable, {ReceiptImage? receipt});

  /// [receipt] mengganti foto nota; [removeReceipt] menghapus foto lama.
  Future<void> update(
    String companyId,
    Payable payable, {
    ReceiptImage? receipt,
    bool removeReceipt = false,
  });

  /// [hasReceipt] ikut menghapus foto nota dalam satu batch.
  Future<void> delete(String companyId, String id, {bool hasReceipt = false});

  /// Foto nota utang; null bila tidak ada.
  Future<ReceiptImage?> fetchReceipt(String companyId, String id);
  Future<void> approve(String companyId, String id);
  Future<void> reject(String companyId, String id, String reason);
}
