import '../../features/transactions/domain/bill.dart';
import '../../features/transactions/domain/finance_transaction.dart';
import '../utils/rupiah.dart';

/// Satu notifikasi pengingat jatuh tempo yang akan dijadwalkan.
class PlannedReminder {
  const PlannedReminder({
    required this.key,
    required this.at,
    required this.title,
    required this.body,
  });

  /// Identitas stabil (jenis + ID tagihan + hari) untuk membandingkan rencana.
  final String key;

  /// Waktu lokal perangkat (jam dinding), tanpa zona.
  final DateTime at;
  final String title;
  final String body;

  @override
  bool operator ==(Object other) =>
      other is PlannedReminder &&
      other.key == key &&
      other.at == at &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(key, at, title, body);
}

/// Menyusun pengingat H-1 dan hari-H pukul [hour] untuk tagihan yang sudah
/// disetujui dan belum lunas. Waktu yang sudah lewat dilewati.
abstract final class DueReminderPlanner {
  static const hour = 8;

  /// Batas aman jumlah alarm terjadwal (Android membatasi ~500 per aplikasi).
  static const maxReminders = 60;

  static List<PlannedReminder> plan({
    required Iterable<Bill> receivables,
    required Iterable<Bill> payables,
    required Iterable<FinanceTransaction> transactions,
    required DateTime now,
  }) {
    final approved = transactions
        .where((tx) => tx.status == TransactionStatus.approved)
        .toList();
    final result = <PlannedReminder>[];

    void add(Bill bill, {required bool isReceivable}) {
      if (!bill.isApproved) return;
      final settlement = bill.settlement(approved);
      if (settlement.isPaid) return;
      final due = bill.dueDate;
      final kind = isReceivable ? 'Piutang' : 'Utang';
      final party = isReceivable
          ? 'dari ${bill.partyName}'
          : 'ke ${bill.partyName}';
      final remaining = formatRupiah(settlement.remaining);
      for (final (offset, label) in [(1, 'besok'), (0, 'hari ini')]) {
        final at = DateTime(due.year, due.month, due.day - offset, hour);
        if (!at.isAfter(now)) continue;
        result.add(
          PlannedReminder(
            key: '${isReceivable ? 'ar' : 'ap'}:${bill.id}:$offset',
            at: at,
            title: '$kind ${bill.number} jatuh tempo $label',
            body: isReceivable
                ? 'Sisa $remaining $party. Jangan lupa ditagih.'
                : 'Sisa $remaining $party. Siapkan pembayarannya.',
          ),
        );
      }
    }

    for (final bill in receivables) {
      add(bill, isReceivable: true);
    }
    for (final bill in payables) {
      add(bill, isReceivable: false);
    }
    result.sort((a, b) {
      final byTime = a.at.compareTo(b.at);
      return byTime != 0 ? byTime : a.key.compareTo(b.key);
    });
    return result.length > maxReminders
        ? result.sublist(0, maxReminders)
        : result;
  }
}

/// Penjadwal notifikasi perangkat. Implementasi asli memakai notifikasi lokal;
/// test cukup tidak memasang apa pun.
abstract interface class ReminderNotifier {
  /// Mengganti seluruh jadwal dengan [reminders].
  Future<void> sync(List<PlannedReminder> reminders);

  /// Menghapus seluruh jadwal (mis. saat keluar akun).
  Future<void> clear();
}
