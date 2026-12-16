import '../../../core/utils/rupiah.dart';
import '../../transactions/domain/finance_transaction.dart';

/// Kabar bahwa transaksi yang diajukan pengguna sudah diputuskan Manager.
class ApprovalUpdate {
  const ApprovalUpdate(this.transaction);
  final FinanceTransaction transaction;

  String get id => transaction.id;
  bool get approved => transaction.status == TransactionStatus.approved;

  /// Waktu keputusan (server).
  DateTime get at => transaction.approvedAt!;

  String get title => approved ? 'Transaksi disetujui' : 'Transaksi ditolak';

  String get body {
    final tx = transaction;
    final what =
        '${tx.type.label} ${formatRupiah(tx.amount)} · ${tx.description}';
    final reason = tx.rejectReason?.trim() ?? '';
    if (approved) return '$what sudah masuk pembukuan.';
    return reason.isEmpty ? what : '$what. Alasan: $reason';
  }

  /// Keputusan atas transaksi yang dibuat [userId], terbaru lebih dulu.
  /// Transaksi yang disetujui sendiri (Manager yang juga mencatat) tidak
  /// dikabarkan karena pengguna sudah tahu.
  static List<ApprovalUpdate> forUser(
    Iterable<FinanceTransaction> transactions,
    String userId, {
    int limit = 50,
  }) {
    final result = [
      for (final tx in transactions)
        if (tx.createdBy == userId &&
            tx.status != TransactionStatus.pending &&
            tx.approvedAt != null &&
            tx.approvedBy != userId)
          ApprovalUpdate(tx),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return result.length > limit ? result.sublist(0, limit) : result;
  }
}

/// Menampilkan notifikasi perangkat untuk satu kabar persetujuan.
abstract interface class ApprovalAlerts {
  Future<void> show(ApprovalUpdate update);
}

/// Penanda waktu per pengguna dan perusahaan: kabar mana yang sudah dibaca
/// dan sudah dinotifikasikan. Disimpan di perangkat.
abstract interface class NoticeStore {
  Future<DateTime?> read(String key);
  Future<void> write(String key, DateTime value);
}

/// Penyimpanan di memori, untuk test dan bila penyimpanan perangkat gagal.
class MemoryNoticeStore implements NoticeStore {
  final _values = <String, DateTime>{};

  @override
  Future<DateTime?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, DateTime value) async => _values[key] = value;
}
