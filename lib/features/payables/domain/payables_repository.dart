import '../../transactions/domain/bill.dart';
import '../../transactions/domain/finance_transaction.dart';
import 'payable.dart';

abstract interface class PayablesRepository {
  Stream<List<Payable>> watchPayables(String companyId);

  /// Transaksi pengeluaran yang tertaut ke utang (`payableId`).
  /// Pelunasan dihitung dengan [Bill.settlement].
  Stream<List<FinanceTransaction>> watchPayments(String companyId);
  String newPayableId(String companyId);

  /// Field yang disimpan: isian pembuat dari [payable]; status dan
  /// metadata ditetapkan repository.
  Future<void> create(String companyId, Payable payable);
  Future<void> update(String companyId, Payable payable);
  Future<void> delete(String companyId, String id);
  Future<void> approve(String companyId, String id);
  Future<void> reject(String companyId, String id, String reason);
}
