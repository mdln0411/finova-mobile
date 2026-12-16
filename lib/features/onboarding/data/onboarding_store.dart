import 'dart:developer' as developer;

import 'package:shared_preferences/shared_preferences.dart';

/// Menyimpan apakah onboarding sudah pernah dilihat di perangkat ini.
abstract interface class OnboardingStore {
  Future<bool> isDone();
  Future<void> markDone();
}

/// [OnboardingStore] di penyimpanan perangkat. Bila gagal dibaca, onboarding
/// dianggap sudah dilihat agar pengguna tidak tertahan di layar pembuka.
class SharedPrefsOnboardingStore implements OnboardingStore {
  static const _key = 'onboarding_done_v1';

  SharedPreferencesAsync? _instance;
  SharedPreferencesAsync get _prefs => _instance ??= SharedPreferencesAsync();

  @override
  Future<bool> isDone() async {
    try {
      return await _prefs.getBool(_key) ?? false;
    } catch (error) {
      developer.log('baca gagal: $error', name: 'finova.onboarding');
      return true;
    }
  }

  @override
  Future<void> markDone() async {
    try {
      await _prefs.setBool(_key, true);
    } catch (error) {
      developer.log('simpan gagal: $error', name: 'finova.onboarding');
    }
  }
}

/// Penyimpanan di memori, untuk test.
class MemoryOnboardingStore implements OnboardingStore {
  MemoryOnboardingStore({this.done = false});
  bool done;

  @override
  Future<bool> isDone() async => done;

  @override
  Future<void> markDone() async => done = true;
}
