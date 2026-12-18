import '../../../core/utils/rupiah.dart';
import '../../transactions/domain/finance_transaction.dart';

/// Kabar transaksi: untuk pengaju, keputusan Manager atas transaksinya;
/// untuk Manager, transaksi baru dari anggota lain yang menunggu keputusan.
class ApprovalUpdate {
  const ApprovalUpdate(this.transaction);
  final FinanceTransaction transaction;

  String get id => transaction.id;

  /// Kunci satu kabar: transaksi + waktunya. Kabar baru atas transaksi yang
  /// sama (mis. menunggu → disetujui) punya kunci berbeda.
  String get noticeKey => '$id@${at.millisecondsSinceEpoch}';
  bool get approved => transaction.status == TransactionStatus.approved;

  /// Transaksi baru yang menunggu persetujuan (kabar untuk Manager).
  bool get awaitingApproval => transaction.isPending;

  /// Waktu kabar (server): saat diajukan atau saat diputuskan.
  DateTime get at =>
      awaitingApproval ? transaction.createdAt : transaction.approvedAt!;

  String get title => awaitingApproval
      ? 'Transaksi baru perlu persetujuan'
      : approved
      ? 'Transaksi disetujui'
      : 'Transaksi ditolak';

  String get body {
    final tx = transaction;
    final what =
        '${tx.type.label} ${formatRupiah(tx.amount)} · ${tx.description}';
    final reason = tx.rejectReason?.trim() ?? '';
    if (awaitingApproval) return '$what menunggu persetujuan Anda.';
    if (approved) return '$what sudah masuk pembukuan.';
    return reason.isEmpty ? what : '$what. Alasan: $reason';
  }

  /// Kabar untuk [userId], terbaru lebih dulu:
  /// - keputusan atas transaksi yang dibuatnya. Transaksi yang disetujui
  ///   sendiri (Manager yang juga mencatat) tidak dikabarkan;
  /// - bila [isManager], transaksi anggota lain yang masih menunggu. Kabar
  ///   ini hilang dari daftar begitu transaksinya diputuskan.
  static List<ApprovalUpdate> forUser(
    Iterable<FinanceTransaction> transactions,
    String userId, {
    bool isManager = false,
    int limit = 50,
  }) {
    final result = [
      for (final tx in transactions)
        if (tx.createdBy == userId &&
                tx.status != TransactionStatus.pending &&
                tx.approvedAt != null &&
                tx.approvedBy != userId ||
            isManager &&
                tx.isPending &&
                !tx.isSyncing &&
                tx.createdBy != userId)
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

  /// Kumpulan [ApprovalUpdate.noticeKey] yang dihapus dari kotak masuk.
  Future<Set<String>> readKeys(String key);
  Future<void> writeKeys(String key, Set<String> values);
}

/// Penyimpanan di memori, untuk test dan bila penyimpanan perangkat gagal.
class MemoryNoticeStore implements NoticeStore {
  final _values = <String, DateTime>{};
  final _keys = <String, Set<String>>{};

  @override
  Future<DateTime?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, DateTime value) async => _values[key] = value;

  @override
  Future<Set<String>> readKeys(String key) async => {...?_keys[key]};

  @override
  Future<void> writeKeys(String key, Set<String> values) async =>
      _keys[key] = {...values};
}
