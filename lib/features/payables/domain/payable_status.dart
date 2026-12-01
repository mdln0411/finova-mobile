import '../../transactions/domain/bill.dart';
import '../../transactions/domain/finance_transaction.dart';
import 'payable.dart';

class PayableFailure implements Exception {
  const PayableFailure(this.message);
  final String message;
}

extension PayableWorkflow on Payable {
  bool get isPending => status == TransactionStatus.pending;

  bool canModify(String? uid) => isPending && uid != null && createdBy == uid;

  /// Pembayaran yang tertaut ke utang ini (semua status), terbaru lebih dulu.
  List<FinanceTransaction> paymentsFrom(Iterable<FinanceTransaction> items) =>
      items
          .where((tx) => tx.type == paymentType && linkedBillId(tx) == id)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  String statusLabel(BillSettlement settlement, {DateTime? today}) {
    if (status == TransactionStatus.pending) return 'Menunggu persetujuan';
    if (status == TransactionStatus.rejected) return status.label;
    if (isOverdue(today ?? DateTime.now(), settlement)) return 'Terlambat';
    return switch (settlement.status) {
      SettlementStatus.unpaid => 'Belum dibayar',
      SettlementStatus.partial => 'Sebagian',
      SettlementStatus.paid => 'Lunas',
    };
  }
}
