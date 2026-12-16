import 'dart:developer' as developer;

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/approval_update.dart';

/// [NoticeStore] di penyimpanan perangkat. Galat ditelan: tanpa penanda,
/// kabar hanya dianggap belum dibaca, bukan fungsi inti yang rusak.
class SharedPrefsNoticeStore implements NoticeStore {
  /// Dibuat saat pertama dipakai, di dalam try: tanpa plugin (mis. test)
  /// konstruktornya melempar galat.
  SharedPreferencesAsync? _instance;
  SharedPreferencesAsync get _prefs => _instance ??= SharedPreferencesAsync();

  @override
  Future<DateTime?> read(String key) async {
    try {
      final millis = await _prefs.getInt(key);
      return millis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
    } catch (error) {
      developer.log('baca gagal: $error', name: 'finova.notice');
      return null;
    }
  }

  @override
  Future<void> write(String key, DateTime value) async {
    try {
      await _prefs.setInt(key, value.millisecondsSinceEpoch);
    } catch (error) {
      developer.log('simpan gagal: $error', name: 'finova.notice');
    }
  }
}
