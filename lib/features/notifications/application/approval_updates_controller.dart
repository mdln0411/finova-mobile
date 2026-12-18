import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../transactions/domain/transactions_repository.dart';
import '../domain/approval_update.dart';

/// Memantau transaksi milik pengguna yang sedang masuk dan mengabarkan
/// ketika Manager menyetujui atau menolaknya: notifikasi perangkat untuk
/// keputusan baru, plus kotak masuk dengan penanda belum dibaca.
///
/// Notifikasi hanya muncul selama aplikasi berjalan (termasuk di latar).
/// Keputusan yang terjadi saat aplikasi ditutup dikabarkan begitu aplikasi
/// dibuka lagi, karena penandanya disimpan di perangkat.
class ApprovalUpdatesController extends ChangeNotifier {
  ApprovalUpdatesController({
    required this.repository,
    NoticeStore? store,
    this.alerts,
    DateTime Function()? clock,
  }) : store = store ?? MemoryNoticeStore(),
       _clock = clock ?? DateTime.now;

  final TransactionsRepository repository;
  final NoticeStore store;
  final ApprovalAlerts? alerts;
  final DateTime Function() _clock;

  /// Batas notifikasi sekaligus agar tidak membanjiri perangkat.
  static const maxAlertsAtOnce = 5;

  StreamSubscription<Object?>? _subscription;
  String? _companyId;
  String? _userId;
  bool _isManager = false;
  int _generation = 0;
  bool _disposed = false;

  DateTime? _readMark;
  DateTime? _alertMark;

  /// ID kabar yang sudah dinotifikasikan dan waktunya sama dengan
  /// [_alertMark]; hanya di memori sesi ini.
  final _alertedAtMark = <String>{};
  bool _seeded = false;

  /// Kabar terbaru lebih dulu, tanpa yang sudah dihapus pengguna.
  List<ApprovalUpdate> updates = const [];

  /// Semua kabar dari server, termasuk yang dihapus dari kotak masuk.
  List<ApprovalUpdate> _all = const [];

  /// [ApprovalUpdate.noticeKey] yang dihapus; disimpan di perangkat.
  Set<String> _dismissed = {};

  void _applyDismissed() => updates = _all
      .where((u) => !_dismissed.contains(u.noticeKey))
      .toList(growable: false);

  bool isUnread(ApprovalUpdate update) {
    final mark = _readMark;
    return mark != null && update.at.isAfter(mark);
  }

  int get unreadCount => updates.where(isUnread).length;

  String _key(String kind) => 'approval_$kind:$_userId:$_companyId';

  /// Mengganti pengguna/perusahaan yang dipantau; null berarti berhenti.
  /// [isManager]: ikut mengabarkan transaksi baru yang menunggu persetujuan.
  void bind({String? companyId, String? userId, bool isManager = false}) {
    if (companyId == _companyId &&
        userId == _userId &&
        isManager == _isManager) {
      return;
    }
    _companyId = companyId;
    _userId = userId;
    _isManager = isManager;
    final generation = ++_generation;
    unawaited(_subscription?.cancel());
    _subscription = null;
    updates = const [];
    _all = const [];
    _dismissed = {};
    _readMark = null;
    _alertMark = null;
    _alertedAtMark.clear();
    _seeded = false;
    _emit();
    if (companyId == null || userId == null) return;
    unawaited(_start(generation, companyId, userId));
  }

  Future<void> _start(int generation, String companyId, String userId) async {
    final now = _clock().toUtc();
    var read = await store.read(_key('read'));
    var alerted = await store.read(_key('alerted'));
    final dismissed = await store.readKeys(_key('dismissed'));
    if (_stale(generation)) return;
    _dismissed = dismissed;
    // Pertama kali di perangkat ini: keputusan lama tidak dikabarkan ulang.
    if (read == null) {
      read = now;
      await store.write(_key('read'), now);
    }
    if (alerted == null) {
      alerted = now;
      await store.write(_key('alerted'), now);
    }
    if (_stale(generation)) return;
    _readMark = read;
    _alertMark = alerted;
    _subscription = _defer(() => repository.watchTransactions(companyId))
        .listen(
          (items) {
            if (_stale(generation)) return;
            _all = ApprovalUpdate.forUser(items, userId, isManager: _isManager);
            _applyDismissed();
            _emit();
            unawaited(_alertNew(generation));
          },
          // Gagal memuat cukup tanpa kabar; halaman transaksi menampilkan
          // galatnya sendiri.
          onError: (Object _) {},
        );
  }

  Future<void> _alertNew(int generation) async {
    final mark = _alertMark;
    if (mark == null || updates.isEmpty) return;
    if (!_seeded) {
      // Penanda dari sesi lalu: kabar tepat pada waktunya sudah dikabarkan.
      _seeded = true;
      _alertedAtMark.addAll(
        updates.where((u) => u.at.isAtSameMomentAs(mark)).map((u) => u.id),
      );
    }
    // Kabar yang waktunya sama persis dengan penanda belum tentu sudah
    // dinotifikasikan (dua keputusan dalam milidetik yang sama).
    final fresh = updates
        .where(
          (u) =>
              u.at.isAfter(mark) ||
              u.at.isAtSameMomentAs(mark) && !_alertedAtMark.contains(u.id),
        )
        .toList();
    if (fresh.isEmpty) return;
    final newest = fresh.first.at;
    if (!newest.isAtSameMomentAs(mark)) _alertedAtMark.clear();
    _alertedAtMark.addAll(
      fresh.where((u) => u.at.isAtSameMomentAs(newest)).map((u) => u.id),
    );
    _alertMark = newest;
    await store.write(_key('alerted'), newest);
    final notifier = alerts;
    if (notifier == null || _stale(generation)) return;
    for (final update in fresh.take(maxAlertsAtOnce)) {
      await notifier.show(update);
    }
  }

  /// Kotak masuk dibuka: semua kabar dianggap sudah dibaca.
  Future<void> markAllRead() async {
    if (updates.isEmpty || unreadCount == 0) return;
    final newest = updates.first.at;
    _readMark = newest;
    _emit();
    await store.write(_key('read'), newest);
  }

  /// Menghapus satu kabar dari kotak masuk perangkat ini. Transaksinya
  /// tidak berubah; kabar baru atas transaksi yang sama tetap muncul.
  Future<void> dismiss(ApprovalUpdate update) async {
    final userId = _userId;
    final companyId = _companyId;
    if (userId == null || companyId == null) return;
    final key = _key('dismissed');
    // Kunci kabar yang sudah tidak ada di server dibuang agar tidak menumpuk.
    final live = {for (final u in _all) u.noticeKey};
    _dismissed = {..._dismissed.where(live.contains), update.noticeKey};
    _applyDismissed();
    _emit();
    await store.writeKeys(key, _dismissed);
  }

  bool _stale(int generation) => _disposed || generation != _generation;

  static Stream<T> _defer<T>(Stream<T> Function() create) async* {
    yield* create();
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
