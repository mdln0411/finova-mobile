import 'package:finova/app/app.dart';
import 'package:finova/app/theme/app_theme.dart';
import 'package:finova/features/onboarding/data/onboarding_store.dart';
import 'package:finova/features/onboarding/presentation/onboarding_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_auth_repository.dart';
import 'support/fake_company_repository.dart';

void main() {
  Future<bool Function()> pumpOnboarding(
    WidgetTester tester, {
    Size size = const Size(400, 860),
  }) async {
    var done = false;
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: OnboardingPage(onDone: () => done = true),
      ),
    );
    // Hiasan beranimasi berulang: pump dengan durasi, bukan pumpAndSettle.
    await settle(tester);
    return () => done;
  }

  testWidgets('Dua layar: Lanjut lalu Mulai sekarang menutup onboarding', (
    tester,
  ) async {
    final done = await pumpOnboarding(tester);
    expect(find.textContaining('Struk menumpuk'), findsOneWidget);
    expect(find.text('Lanjut'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await settle(tester);
    expect(find.textContaining('biar Novi yang mencatat'), findsOneWidget);
    expect(find.text('Mulai sekarang'), findsOneWidget);
    expect(done(), isFalse);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pump();
    expect(done(), isTrue);
  });

  testWidgets('Lewati langsung menutup onboarding', (tester) async {
    final done = await pumpOnboarding(tester);
    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pump();
    expect(done(), isTrue);
  });

  testWidgets('Di aplikasi: tampil sebelum login, Lewati membuka login', (
    tester,
  ) async {
    final store = MemoryOnboardingStore();
    final auth = await readyAuth(repository: FakeAuthRepository());
    await tester.pumpWidget(
      FinovaApp(
        authController: auth,
        companyRepository: FakeCompanyRepository(),
        onboardingStore: store,
      ),
    );
    // Splash berjalan lebih dulu.
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
    expect(find.byType(OnboardingPage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await settle(tester);
    expect(find.byType(OnboardingPage), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
    expect(store.done, isTrue);
  });

  testWidgets('Di aplikasi: tetap tampil saat dibuka ulang sebelum login', (
    tester,
  ) async {
    final store = MemoryOnboardingStore(done: true);
    final auth = await readyAuth(repository: FakeAuthRepository());
    await tester.pumpWidget(
      FinovaApp(
        authController: auth,
        companyRepository: FakeCompanyRepository(),
        onboardingStore: store,
      ),
    );
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
    expect(find.byType(OnboardingPage), findsOneWidget);
  });

  testWidgets('Di aplikasi: Lanjut lalu Mulai sekarang membuka login', (
    tester,
  ) async {
    final store = MemoryOnboardingStore();
    final auth = await readyAuth(repository: FakeAuthRepository());
    await tester.pumpWidget(
      FinovaApp(
        authController: auth,
        companyRepository: FakeCompanyRepository(),
        onboardingStore: store,
      ),
    );
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await settle(tester);
    expect(find.text('Mulai sekarang'), findsOneWidget);
    await tester.tap(find.text('Mulai sekarang'));
    await settle(tester);
    expect(find.byType(OnboardingPage), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
    expect(store.done, isTrue);
  });

  testWidgets('Layar kecil dan teks besar tidak overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpOnboarding(tester, size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });
}

/// Memajukan waktu beberapa frame (pumpAndSettle tak pernah selesai
/// karena hiasan beranimasi berulang).
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
