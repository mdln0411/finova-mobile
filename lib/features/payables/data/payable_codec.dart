import 'package:cloud_firestore/cloud_firestore.dart';

import '../../transactions/domain/finance_transaction.dart';
import '../domain/payable.dart';
import '../domain/payable_status.dart';

abstract final class PayableCodec {
  static Map<String, dynamic> draftValues(Payable payable) => {
    'supplierName': payable.supplierName.trim(),
    'number': payable.number.trim(),
    'amount': payable.amount,
    'expenseAccountId': payable.expenseAccountId,
    'issueDate': Timestamp.fromDate(dateOnly(payable.issueDate)),
    'dueDate': Timestamp.fromDate(dateOnly(payable.dueDate)),
    'description': payable.description.trim(),
  };

  static Payable fromDocument(String id, Map<String, dynamic> data) {
    final status = TransactionStatus.values
        .where((value) => value.name == data['status'])
        .firstOrNull;
    final amount = data['amount'];
    final issueDate = data['issueDate'];
    final dueDate = data['dueDate'];
    final createdAt = data['createdAt'];
    final approvedAt = data['approvedAt'];
    final approvedBy = data['approvedBy'];
    final rejectReason = data['rejectReason'];
    if (status == null ||
        data['supplierName'] is! String ||
        data['number'] is! String ||
        amount is! int ||
        amount <= 0 ||
        data['expenseAccountId'] is! String ||
        issueDate is! Timestamp ||
        dueDate is! Timestamp ||
        data['description'] is! String ||
        data['createdBy'] is! String ||
        createdAt is! Timestamp ||
        (approvedAt != null && approvedAt is! Timestamp) ||
        (approvedBy != null && approvedBy is! String) ||
        (rejectReason != null && rejectReason is! String)) {
      throw const PayableFailure(
        'Format utang belum sesuai. Hubungi Manager untuk memeriksa data.',
      );
    }
    return Payable(
      id: id,
      supplierName: data['supplierName'] as String,
      number: data['number'] as String,
      amount: amount,
      issueDate: issueDate.toDate().toUtc(),
      dueDate: dueDate.toDate().toUtc(),
      description: data['description'] as String,
      expenseAccountId: data['expenseAccountId'] as String,
      status: status,
      createdBy: data['createdBy'] as String,
      createdAt: createdAt.toDate(),
      approvedBy: approvedBy as String?,
      approvedAt: (approvedAt as Timestamp?)?.toDate(),
      rejectReason: rejectReason as String?,
    );
  }
}
