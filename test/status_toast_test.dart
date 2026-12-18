import 'package:finova/core/widgets/status_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app() => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () => showStatusToast(
            context,
            title: 'Akun ditambahkan',
            message: '5700 · Beban operasional',
          ),
          child: const Text('tampilkan'),
        ),
      ),
    ),
  ),
);

Future<void> _show(WidgetTester tester) async {
  await tester.pumpWidget(_app());
  await tester.tap(find.text('tampilkan'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Toast tampil di atas layar dan hilang setelah 3 detik', (
    tester,
  ) async {
    await _show(tester);
    expect(find.text('Akun ditambahkan'), findsOneWidget);
    final top = tester.getTopLeft(find.text('Akun ditambahkan')).dy;
    expect(top, lessThan(150), reason: 'balon berada di bagian atas');

    await tester.pump(const Duration(milliseconds: 2500));
    expect(find.text('Akun ditambahkan'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Akun ditambahkan'), findsNothing);
  });

  testWidgets('Toast dapat ditutup lebih awal lewat tombol ✕', (tester) async {
    await _show(tester);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Akun ditambahkan'), findsNothing);
  });

  testWidgets('Toast dapat ditutup dengan digeser ke atas', (tester) async {
    await _show(tester);
    await tester.fling(
      find.text('Akun ditambahkan'),
      const Offset(0, -120),
      800,
    );
    await tester.pumpAndSettle();
    expect(find.text('Akun ditambahkan'), findsNothing);
  });

  testWidgets('Toast baru menggantikan toast lama', (tester) async {
    await _show(tester);
    await tester.tap(find.text('tampilkan'));
    await tester.pumpAndSettle();
    expect(find.text('Akun ditambahkan'), findsOneWidget);
  });
}
