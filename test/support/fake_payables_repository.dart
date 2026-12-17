import 'dart:async';

import 'package:finova/features/payables/domain/payable.dart';
import 'package:finova/features/payables/domain/payables_repository.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:finova/features/transactions/domain/transaction_receipt.dart';

class FakePayablesRepository implements PayablesRepository {
  FakePayablesRepository({this.uid = 'test-user'});

  final String uid;
  List<Payable> items = [];
  List<FinanceTransaction> payments = [];
  final calls = <String>[];

  /// Foto nota tersimpan per ID tagihan.
  final receipts = <String, ReceiptImage>{};
  int _seq = 0;
  final _payableEvents = StreamController<List<Payable>>.broadcast();
  final _paymentEvents = StreamController<List<FinanceTransaction>>.broadcast();

  void _publishPayables() {
    items.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    _payableEvents.add(List.unmodifiable(items));
  }

  void _replace(Payable value) {
    items = [for (final item in items) item.id == value.id ? value : item];
  }

  Payable _copy(
    Payable old, {
    Payable? fields,
    TransactionStatus? status,
    String? reason,
    bool? hasReceipt,
  }) {
    final source = fields ?? old;
    return Payable(
      id: old.id,
      supplierName: source.supplierName.trim(),
      number: source.number.trim(),
      amount: source.amount,
      issueDate: dateOnly(source.issueDate),
      dueDate: dateOnly(source.dueDate),
      description: source.description.trim(),
      expenseAccountId: source.expenseAccountId,
      status: status ?? old.status,
      createdBy: old.createdBy,
      createdAt: old.createdAt,
      approvedBy: status == null ? old.approvedBy : uid,
      approvedAt: status == null ? old.approvedAt : DateTime.now(),
      rejectReason: status == null ? old.rejectReason : reason,
      hasReceipt: hasReceipt ?? old.hasReceipt,
    );
  }

  @override
  Stream<List<Payable>> watchPayables(String companyId) async* {
    yield List.unmodifiable(items);
    yield* _payableEvents.stream;
  }

  @override
  Stream<List<FinanceTransaction>> watchPayments(String companyId) async* {
    yield List.unmodifiable(payments);
    yield* _paymentEvents.stream;
  }

  @override
  String newPayableId(String companyId) => 'payable-${++_seq}';

  @override
  Future<void> create(
    String companyId,
    Payable payable, {
    ReceiptImage? receipt,
  }) async {
    calls.add('create:${payable.id}');
    if (items.any((item) => item.id == payable.id)) return;
    if (receipt != null) receipts[payable.id] = receipt;
    final created = Payable(
      id: payable.id,
      supplierName: payable.supplierName,
      number: payable.number,
      amount: payable.amount,
      issueDate: payable.issueDate,
      dueDate: payable.dueDate,
      description: payable.description,
      expenseAccountId: payable.expenseAccountId,
      status: TransactionStatus.pending,
      createdBy: uid,
      createdAt: DateTime.now(),
      hasReceipt: receipt != null,
    );
    items = [...items, _copy(created)];
    _publishPayables();
  }

  @override
  Future<void> update(
    String companyId,
    Payable payable, {
    ReceiptImage? receipt,
    bool removeReceipt = false,
  }) async {
    calls.add('update:${payable.id}');
    final old = items.firstWhere((item) => item.id == payable.id);
    if (receipt != null) {
      receipts[payable.id] = receipt;
    } else if (removeReceipt) {
      receipts.remove(payable.id);
    }
    _replace(
      _copy(old, fields: payable, hasReceipt: receipts.containsKey(payable.id)),
    );
    _publishPayables();
  }

  @override
  Future<void> delete(
    String companyId,
    String id, {
    bool hasReceipt = false,
  }) async {
    calls.add('delete:$id');
    receipts.remove(id);
    items = items.where((item) => item.id != id).toList();
    _publishPayables();
  }

  @override
  Future<ReceiptImage?> fetchReceipt(String companyId, String id) async =>
      receipts[id];

  @override
  Future<void> approve(String companyId, String id) async {
    calls.add('approve:$id');
    final old = items.firstWhere((item) => item.id == id);
    _replace(_copy(old, status: TransactionStatus.approved));
    _publishPayables();
  }

  @override
  Future<void> reject(String companyId, String id, String reason) async {
    calls.add('reject:$id:$reason');
    final old = items.firstWhere((item) => item.id == id);
    _replace(_copy(old, status: TransactionStatus.rejected, reason: reason));
    _publishPayables();
  }

  void publishPayments(List<FinanceTransaction> value) {
    payments = value;
    _paymentEvents.add(List.unmodifiable(payments));
  }

  Future<void> dispose() async {
    await _payableEvents.close();
    await _paymentEvents.close();
  }
}

Payable samplePayable({
  String id = 'p1',
  String createdBy = 'test-user',
  TransactionStatus status = TransactionStatus.pending,
  DateTime? issueDate,
  DateTime? dueDate,
  int amount = 150000,
}) => Payable(
  id: id,
  supplierName: 'Pemasok Finova',
  number: 'BILL-001',
  amount: amount,
  issueDate: issueDate ?? DateTime.utc(2026, 3, 1),
  dueDate: dueDate ?? DateTime.utc(2026, 3, 10),
  description: 'Pembelian barang',
  expenseAccountId: '5900',
  status: status,
  createdBy: createdBy,
  createdAt: DateTime.utc(2026, 3, 1),
);
