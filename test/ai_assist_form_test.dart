import 'dart:convert';
import 'dart:typed_data';

import 'package:finova/app/theme/app_theme.dart';
import 'package:finova/core/utils/rupiah.dart';
import 'package:finova/features/ai_assist/data/receipt_text_reader.dart';
import 'package:finova/features/chart_of_accounts/domain/default_chart_of_accounts.dart';
import 'package:finova/features/company/domain/company.dart';
import 'package:finova/features/transactions/application/transactions_controller.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:finova/features/transactions/presentation/transaction_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';

import 'support/fake_transactions_repository.dart';

/// PNG 1x1 yang sah agar pratinjau foto bisa dirender di test.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

const _receiptText = '''
INDOMARET
12/11/2026 14:32 KASIR: RINA
KERTAS HVS A4   52.000
PULPEN           7.000
SUBTOTAL        59.000
TOTAL           64.900
TUNAI          100.000
''';

class _FakePicker extends ImagePickerPlatform {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => XFile.fromData(_png, path: 'struk.png');
}

class _FakeReader implements ReceiptTextReader {
  _FakeReader(this.text);
  final String text;
  final paths = <String>[];

  @override
  bool get isSupported => true;

  @override
  Future<String> read(String imagePath) async {
    paths.add(imagePath);
    return text;
  }
}

void main() {
  late FakeTransactionsRepository repo;
  late TransactionsController controller;

  Future<void> pumpForm(
    WidgetTester tester, {
    ReceiptTextReader? reader,
  }) async {
    repo = FakeTransactionsRepository()
      ..items = [
        sampleTransaction(
          id: 'h1',
          status: TransactionStatus.approved,
          description: 'Kertas HVS dan pulpen',
        ),
        openingCash(),
      ];
    addTearDown(repo.dispose);
    controller = TransactionsController(
      repo,
      companyId: 'c',
      userId: 'test-user',
      role: CompanyRole.finance,
    );
    addTearDown(controller.dispose);
    await tester.pump();
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: TransactionFormPage(
          controller: controller,
          accounts: defaultChartOfAccounts,
          bookkeepingStartDate: DateTime.utc(2026, 1, 1),
          textReader: reader,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Foto struk: AI mengisi form lalu transaksi diajukan pending', (
    tester,
  ) async {
    ImagePickerPlatform.instance = _FakePicker();
    final reader = _FakeReader(_receiptText);
    await pumpForm(tester, reader: reader);
    expect(controller.transactions, hasLength(2));

    await tester.tap(find.text('Galeri'));
    await tester.pumpAndSettle();

    expect(reader.paths, ['struk.png']);
    expect(
      find.text(
        'AI mengisi nominal, tanggal, akun tunai, keterangan, pihak '
        'transaksi, kategori dari struk. '
        'Periksa kembali sebelum mengajukan.',
      ),
      findsOneWidget,
    );
    expect(find.text('64900'), findsOneWidget);
    // Keterangan = isi transaksi; pihak transaksi = nama toko.
    expect(find.text('Belanja kertas hvs a4, pulpen'), findsOneWidget);
    expect(find.text('INDOMARET'), findsOneWidget);
    expect(find.text('Tanggal: 12 Nov 2026'), findsOneWidget);
    // Perusahaan belum punya cost center: kolomnya disembunyikan.
    expect(find.byKey(const ValueKey('cost-center')), findsNothing);
    // Kategori dari riwayat: "kertas", "hvs", "pulpen" → 5900.
    expect(find.text('5900 · Beban lainnya'), findsOneWidget);
    expect(
      find.text('Dipilih AI dari struk. Ubah bila kurang tepat.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Akun Kas/Bank'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1100 · Kas').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajukan transaksi'));
    await tester.pumpAndSettle();

    final created = repo.items.firstWhere(
      (t) => t.id != 'h1' && t.id != 'saldo-awal',
    );
    expect(created.amount, 64900);
    expect(created.categoryAccountId, '5900');
    expect(created.date, DateTime.utc(2026, 11, 12));
    expect(created.hasReceipt, isTrue);
    expect(created.status, TransactionStatus.pending);
    expect(created.description, 'Belanja kertas hvs a4, pulpen');
    expect(created.counterparty, 'INDOMARET');
  });

  testWidgets('OCR tidak menimpa isian yang sudah diketik pengguna', (
    tester,
  ) async {
    ImagePickerPlatform.instance = _FakePicker();
    await pumpForm(tester, reader: _FakeReader(_receiptText));
    await tester.enterText(
      find.widgetWithText(TextField, 'Nominal (Rp)'),
      '50000',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Keterangan'),
      'Beli ATK',
    );
    await tester.tap(find.text('Galeri'));
    await tester.pumpAndSettle();
    expect(find.text('50000'), findsOneWidget);
    expect(find.text('Beli ATK'), findsOneWidget);
    expect(find.textContaining('AI mengisi tanggal'), findsOneWidget);
    // Nominal yang beda dari struk ditandai, bukan ditimpa.
    expect(find.textContaining('Nominal berbeda dari struk'), findsOneWidget);
    final hint = find.byKey(const ValueKey('receipt-hint-amount'));
    expect(hint, findsOneWidget);
    expect(find.text('Struk: ${formatRupiah(64900)}'), findsOneWidget);

    await tester.tap(find.descendant(of: hint, matching: find.text('Pakai')));
    await tester.pumpAndSettle();
    expect(find.text('64900'), findsOneWidget);
    expect(hint, findsNothing);
  });

  testWidgets('Semua kolom sudah diisi dan cocok: struk dinyatakan cocok', (
    tester,
  ) async {
    ImagePickerPlatform.instance = _FakePicker();
    await pumpForm(tester, reader: _FakeReader(_receiptText));
    await tester.enterText(
      find.widgetWithText(TextField, 'Nominal (Rp)'),
      '64900',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Keterangan'),
      'Beli ATK',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Pihak transaksi (opsional)'),
      'Indomaret',
    );
    await tester.tap(find.text('Galeri'));
    await tester.pumpAndSettle();
    expect(find.textContaining('berbeda dari struk'), findsNothing);
    expect(find.byKey(const ValueKey('receipt-hint-amount')), findsNothing);
    expect(
      find.byKey(const ValueKey('receipt-hint-counterparty')),
      findsNothing,
    );
  });

  testWidgets('Saran kategori muncul saat mengetik dan bisa dipilih', (
    tester,
  ) async {
    await pumpForm(tester, reader: _FakeReader(''));
    expect(find.text('Saran kategori AI'), findsNothing);

    await tester.enterText(
      find.widgetWithText(TextField, 'Keterangan'),
      'Bensin pertalite ke klien',
    );
    await tester.pumpAndSettle();
    expect(find.text('Saran kategori AI'), findsOneWidget);
    expect(find.textContaining('"bensin"'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-suggestion-5500')));
    await tester.pumpAndSettle();
    expect(find.text('5500 · Beban transportasi'), findsOneWidget);
  });

  testWidgets('Struk pemasukan: pihak = pelanggan, keterangan penjualan', (
    tester,
  ) async {
    ImagePickerPlatform.instance = _FakePicker();
    await pumpForm(tester, reader: _FakeReader(_salesText));
    await tester.tap(find.text('Pemasukan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galeri'));
    await tester.pumpAndSettle();

    expect(find.text('Toko Rahayu'), findsOneWidget);
    expect(find.text('CV SINAR KRIYA'), findsNothing);
    expect(
      find.text('Penjualan tas anyaman pandan, dompet batik tulis'),
      findsOneWidget,
    );
    expect(find.text('4100 · Penjualan barang'), findsOneWidget);
  });

  testWidgets('Ganti jenis setelah OCR: isian AI disusun ulang', (
    tester,
  ) async {
    ImagePickerPlatform.instance = _FakePicker();
    await pumpForm(tester, reader: _FakeReader(_salesText));
    // Jenis belum dipilih: nota penjualan membuat AI memilih Pemasukan.
    await tester.tap(find.text('Galeri'));
    await tester.pumpAndSettle();
    expect(find.text('Toko Rahayu'), findsOneWidget);
    expect(find.textContaining('Penjualan tas anyaman'), findsOneWidget);
    expect(
      find.textContaining('Dipilih Pemasukan karena struk berisi'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('receipt-hint-type')), findsNothing);

    // Diganti manual ke Pengeluaran: isian disusun ulang, ada peringatan.
    await tester.tap(find.text('Pengeluaran'));
    await tester.pumpAndSettle();
    expect(find.text('CV SINAR KRIYA'), findsOneWidget);
    expect(find.textContaining('Belanja tas anyaman'), findsOneWidget);
    final typeHint = find.byKey(const ValueKey('receipt-hint-type'));
    expect(typeHint, findsOneWidget);

    await tester.tap(
      find.descendant(of: typeHint, matching: find.text('Ganti')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Toko Rahayu'), findsOneWidget);
    expect(find.text('CV SINAR KRIYA'), findsNothing);
    expect(typeHint, findsNothing);

    // Isian yang diketik pengguna tidak ikut diganti.
    await tester.enterText(
      find.widgetWithText(TextField, 'Keterangan'),
      'Order grosir',
    );
    await tester.tap(find.text('Pengeluaran'));
    await tester.pumpAndSettle();
    expect(find.text('Order grosir'), findsOneWidget);
    expect(find.text('CV SINAR KRIYA'), findsOneWidget);
  });
}

const _salesText = '''
CV SINAR KRIYA
NOTA PENJUALAN
Tanggal: 15/12/2026 14:05
Pelanggan: Toko Rahayu
Tas Anyaman Pandan   10 x 75.000   750.000
Dompet Batik Tulis   20 x 35.000   700.000
TOTAL PENJUALAN               Rp 1.450.000
''';
