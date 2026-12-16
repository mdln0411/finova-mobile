import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../features/notifications/domain/approval_update.dart';
import 'due_reminders.dart';

/// Pengingat jatuh tempo lewat notifikasi lokal perangkat. Jadwal tetap
/// berbunyi walau aplikasi ditutup, dan dipasang ulang setelah HP restart.
/// Juga menampilkan kabar persetujuan transaksi ([ApprovalAlerts]).
/// Seluruh galat ditelan (dicatat saja): notifikasi bukan fungsi inti.
class LocalReminderNotifier implements ReminderNotifier, ApprovalAlerts {
  LocalReminderNotifier({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<bool>? _ready;
  bool _permissionAsked = false;
  List<PlannedReminder>? _last;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'due_reminders',
      'Pengingat jatuh tempo',
      channelDescription: 'Pengingat piutang dan utang yang jatuh tempo.',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  static const _approvalDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'approval_updates',
      'Status persetujuan',
      channelDescription:
          'Transaksi baru yang perlu disetujui, dan kabar saat transaksi '
          'yang Anda ajukan disetujui atau ditolak.',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  /// ID notifikasi persetujuan dipisah dari ID pengingat (1..60).
  static int _approvalId(String transactionId) =>
      100000 + (transactionId.hashCode & 0x3FFFFFF);

  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<bool> _init() => _ready ??= () async {
    try {
      tz_data.initializeTimeZones();
      tz.setLocalLocation(_deviceLocation());
      final ok = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      return ok ?? false;
    } catch (error) {
      developer.log('init gagal: $error', name: 'finova.reminder');
      return false;
    }
  }();

  /// Paket timezone tidak membaca zona perangkat; tebak dari offset saat ini
  /// (WIB/WITA/WIT dulu, lalu zona Etc/GMT umum).
  static tz.Location _deviceLocation() {
    final offset = DateTime.now().timeZoneOffset;
    const indonesia = {
      7: 'Asia/Jakarta',
      8: 'Asia/Makassar',
      9: 'Asia/Jayapura',
    };
    if (offset.inMinutes % 60 == 0) {
      final hours = offset.inHours;
      final name =
          indonesia[hours] ??
          (hours == 0
              ? 'Etc/UTC'
              : 'Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}');
      try {
        return tz.getLocation(name);
      } catch (_) {}
    }
    return tz.UTC;
  }

  Future<void> _askPermission() async {
    if (_permissionAsked) return;
    _permissionAsked = true;
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  @override
  Future<void> sync(List<PlannedReminder> reminders) async {
    if (!_supported || listEquals(_last, reminders)) return;
    _last = reminders;
    if (!await _init()) return;
    try {
      await _plugin.cancelAllPendingNotifications();
      if (reminders.isEmpty) return;
      await _askPermission();
      for (var i = 0; i < reminders.length; i++) {
        final r = reminders[i];
        await _plugin.zonedSchedule(
          id: i + 1,
          scheduledDate: tz.TZDateTime(
            tz.local,
            r.at.year,
            r.at.month,
            r.at.day,
            r.at.hour,
            r.at.minute,
          ),
          notificationDetails: _details,
          // Tidak perlu alarm presisi; cukup sekitar jam 08.00.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: r.title,
          body: r.body,
        );
      }
    } catch (error) {
      _last = null; // Coba lagi pada pembaruan data berikutnya.
      developer.log('jadwal gagal: $error', name: 'finova.reminder');
    }
  }

  @override
  Future<void> show(ApprovalUpdate update) async {
    if (!_supported || !await _init()) return;
    try {
      await _askPermission();
      await _plugin.show(
        id: _approvalId(update.id),
        title: update.title,
        body: update.body,
        notificationDetails: _approvalDetails,
      );
    } catch (error) {
      developer.log('notifikasi gagal: $error', name: 'finova.reminder');
    }
  }

  @override
  Future<void> clear() async {
    if (!_supported) return;
    _last = const [];
    if (!await _init()) return;
    try {
      await _plugin.cancelAllPendingNotifications();
    } catch (error) {
      developer.log('hapus jadwal gagal: $error', name: 'finova.reminder');
    }
  }
}
