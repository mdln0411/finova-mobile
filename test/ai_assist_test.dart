import 'package:finova/features/ai_assist/application/transaction_ai_assist.dart';
import 'package:finova/features/ai_assist/domain/category_classifier.dart';
import 'package:finova/features/ai_assist/domain/receipt_parser.dart';
import 'package:finova/features/chart_of_accounts/domain/chart_account.dart';
import 'package:finova/features/chart_of_accounts/domain/default_chart_of_accounts.dart';
import 'package:finova/features/transactions/domain/finance_transaction.dart';
import 'package:flutter_test/flutter_test.dart';

List<ChartAccount> categoriesFor(TransactionType type) =>
    defaultChartOfAccounts.where((a) => isCategoryAccount(a, type)).toList();

FinanceTransaction tx(
  String description,
  String category, {
  TransactionStatus status = TransactionStatus.approved,
  String? receivableId,
}) => FinanceTransaction(
  id: description,
  type: TransactionType.expense,
  amount: 10000,
  date: DateTime.utc(2026, 3, 1),
  description: description,
  cashAccountId: '1100',
  categoryAccountId: category,
  status: status,
  createdBy: 'u1',
  createdAt: DateTime.utc(2026, 3, 1),
  receivableId: receivableId,
);

const minimarket = '''
INDOMARET
PT INDOMARCO PRIMA TBK
JL. GATOT SUBROTO NO. 12
NPWP 01.337.994.6-092.000
12/11/2026 14:32 KASIR: RINA
PULPEN STANDARD AE7   2 x 3.500   7.000
KERTAS HVS A4         1 x 52.000  52.000
SUBTOTAL                          59.000
PPN                                5.900
TOTAL                             64.900
TUNAI                            100.000
KEMBALIAN                         35.100
TERIMA KASIH
''';

const spbu = '''
SPBU PERTAMINA 34.123.45
Jl. Raya Bogor Km 21
Tanggal : 03 Des 2026
Produk  : PERTALITE
Volume  : 10,00 L
Harga/L : Rp 10.000
Total Bayar
Rp 100.000
''';

void main() {
  group('ReceiptParser.parseRupiah', () {
    test('format Indonesia, Inggris, dan desimal', () {
      expect(ReceiptParser.parseRupiah('45.000'), 45000);
      expect(ReceiptParser.parseRupiah('45,000'), 45000);
      expect(ReceiptParser.parseRupiah('1.250.000'), 1250000);
      expect(ReceiptParser.parseRupiah('45.000,00'), 45000);
      expect(ReceiptParser.parseRupiah('45,000.00'), 45000);
      expect(ReceiptParser.parseRupiah('Rp 12.500'), 12500);
      expect(ReceiptParser.parseRupiah(''), isNull);
    });
  });

  group('ReceiptParser.parse', () {
    test('struk minimarket: total bukan subtotal/tunai/kembalian', () {
      final r = ReceiptParser.parse(minimarket);
      expect(r.amount, 64900);
      expect(r.date, DateTime.utc(2026, 11, 12));
      expect(r.merchant, 'INDOMARET');
    });

    test('label total dan nilainya di baris terpisah, bulan bernama', () {
      final r = ReceiptParser.parse(spbu);
      expect(r.amount, 100000);
      expect(r.date, DateTime.utc(2026, 12, 3));
      expect(r.merchant, 'SPBU PERTAMINA 34.123.45');
    });

    test('tanpa label total memakai angka uang terbesar', () {
      final r = ReceiptParser.parse('''
WARUNG BU SRI
Nasi rames   15.000
Es teh        5.000
Telp 0812-3456-7890
''');
      expect(r.amount, 15000);
    });

    test('grand total diutamakan dari total', () {
      final r = ReceiptParser.parse('''
Toko Maju
Total 90.000
Service 10.000
Grand Total 100.000
''');
      expect(r.amount, 100000);
    });

    test('tanggal ISO dan tahun dua digit; tanggal tidak valid ditolak', () {
      expect(
        ReceiptParser.findDate(['2026-02-28 10:00']),
        DateTime.utc(2026, 2, 28),
      );
      expect(ReceiptParser.findDate(['05-01-26']), DateTime.utc(2026, 1, 5));
      expect(ReceiptParser.findDate(['31/02/2026']), isNull);
    });

    test('teks kosong menghasilkan nilai kosong', () {
      final r = ReceiptParser.parse('');
      expect(r.isEmpty, isTrue);
    });
  });

  group('CategoryClassifier', () {
    final expenses = categoriesFor(TransactionType.expense);

    test('tanpa riwayat: memakai kamus kata kunci', () {
      final model = CategoryClassifier.train(const []);
      final top = model.suggest('Bensin pertalite SPBU', expenses).first;
      expect(top.account.code, '5500');
      expect(top.source, SuggestionSource.keyword);
      expect(top.evidence, containsAll(['bensin', 'pertalite', 'spbu']));
    });

    test('kata dari nama akun buatan perusahaan ikut dikenali', () {
      final custom = ChartAccount(
        code: '5700',
        name: 'Beban pemasaran',
        type: AccountType.expense,
        normalBalance: AccountType.expense.normalBalance,
        isPosting: true,
        parentCode: '5000',
      );
      final model = CategoryClassifier.train(const []);
      final top = model.suggest('Biaya pemasaran Instagram', [
        ...expenses,
        custom,
      ]).first;
      expect(top.account.code, '5700');
    });

    test('belajar kebiasaan perusahaan dari riwayat', () {
      // Usaha ini mencatat "lalamove" sebagai HPP (ongkir bahan baku).
      // Kamus menganggapnya pengiriman (5500), tetapi riwayat perusahaan
      // berbobot lebih besar sehingga kebiasaan usaha yang menang.
      final model = CategoryClassifier.train(const [
        LabeledText('Lalamove kirim tepung', '5100'),
        LabeledText('Lalamove bahan kue', '5100'),
        LabeledText('Tepung terigu 25kg', '5100'),
        LabeledText('Gaji Andi November', '5200'),
      ]);
      final top = model.suggest('Lalamove', expenses).first;
      expect(top.account.code, '5100');
      expect(top.source, SuggestionSource.combined);
      expect(top.evidence, contains('lalamove'));
      expect(top.confidence, greaterThan(0.5));
    });

    test('riwayat dan kata kunci digabung, peluang berjumlah ≤ 1', () {
      final model = CategoryClassifier.train(const [
        LabeledText('Grab ke klien', '5500'),
        LabeledText('Sewa ruko Desember', '5300'),
      ]);
      final result = model.suggest('Grab ke bandara', expenses);
      expect(result.first.account.code, '5500');
      expect(result.first.source, SuggestionSource.combined);
      final sum = result.fold<double>(0, (a, s) => a + s.confidence);
      expect(sum, lessThanOrEqualTo(1.0001));
    });

    test('tidak menebak tanpa bukti dan tidak keluar dari kandidat', () {
      final model = CategoryClassifier.train(const [
        LabeledText('Gaji Budi', '5200'),
      ]);
      expect(model.suggest('xyz qwerty', expenses), isEmpty);
      expect(model.suggest('', expenses), isEmpty);
      // "gaji" hanya ada di akun beban; untuk pemasukan tidak boleh muncul.
      final income = categoriesFor(TransactionType.income);
      expect(
        model.suggest('gaji', income).map((s) => s.account.code),
        everyElement(isIn(income.map((a) => a.code))),
      );
    });

    test('teks OCR struk minimarket tidak salah ke transportasi', () {
      final model = CategoryClassifier.train(const [
        LabeledText('Beli ATK kantor', '5900'),
        LabeledText('Kertas HVS dan pulpen', '5900'),
      ]);
      final top = model.suggest('INDOMARET\n$minimarket', expenses).first;
      expect(top.account.code, '5900');
    });
  });

  group('Kasus struk nyata', () {
    final expenses = categoriesFor(TransactionType.expense);
    final model = CategoryClassifier.train(const []);

    const indomaretPromo = '''
INDOMARET
PT INDOMARCO PRIMA TBK
12/12/2026 19:05 KASIR: DEWI
INDOMIE GORENG        3 x 3.100   9.300
AQUA 600ML            2 x 3.500   7.000
SUNLIGHT JRK 755ML    1 x 15.900 15.900
TOTAL                            32.200
TUNAI                            50.000
KEMBALIAN                        17.800
GRATIS ONGKIR 1 JAM SAMPAI
BELANJA ONLINE DI KLIKINDOMARET.COM
LAYANAN KONSUMEN SMS/WA 0811-1500-280
''';

    test('baris promosi dibuang sebelum klasifikasi', () {
      final cleaned = ReceiptParser.withoutPromotions(indomaretPromo);
      expect(cleaned, isNot(contains('ONGKIR')));
      expect(cleaned, isNot(contains('KLIKINDOMARET')));
      expect(cleaned, contains('INDOMIE GORENG'));
      expect(ReceiptParser.parse(indomaretPromo).amount, 32200);
    });

    test('barang di struk menjadi keterangan, nama toko jadi pihak', () {
      final r = ReceiptParser.parse(indomaretPromo);
      expect(r.items, ['INDOMIE GORENG', 'AQUA 600ML', 'SUNLIGHT JRK 755ML']);
      expect(
        r.summary,
        'Belanja indomie goreng, aqua 600ml, sunlight jrk 755ml',
      );
      expect(r.merchant, 'INDOMARET');
      // Struk tanpa daftar barang: keterangan merujuk ke toko.
      expect(ReceiptParser.parse(spbu).summary, startsWith('Belanja di SPBU'));
    });

    test('promo "gratis ongkir" tidak membuat struk jadi transportasi', () {
      final text = ReceiptParser.parse(indomaretPromo).classifiableText;
      final result = model.suggest(text, expenses);
      expect(result.first.account.code, '5900');
      expect(result.map((s) => s.account.code), isNot(contains('5500')));
    });

    test('satu kata kunci saja tidak menghasilkan keyakinan tinggi', () {
      final top = model.suggest('ongkir', expenses).first;
      expect(top.account.code, '5500');
      expect(top.confidence, lessThan(0.5));
    });

    test('kelompok baru diarahkan ke akun khusus bila perusahaan punya', () {
      ChartAccount expense(String code, String name) => ChartAccount(
        code: code,
        name: name,
        type: AccountType.expense,
        normalBalance: AccountType.expense.normalBalance,
        isPosting: true,
        parentCode: '5000',
      );
      final accounts = [
        ...expenses,
        expense('5710', 'Beban konsumsi'),
        expense('5720', 'Beban pengiriman'),
        expense('5730', 'Beban iklan'),
      ];
      String top(String text) =>
          model.suggest(text, accounts).first.account.code;
      expect(top('Nasi kotak rapat dan aqua galon'), '5710');
      expect(top('Ongkir JNE kirim pesanan'), '5720');
      expect(top('Meta ads boost postingan'), '5730');
      // Tanpa akun khusus, jatuh ke akun bawaan.
      String fallback(String text) =>
          model.suggest(text, expenses).first.account.code;
      expect(fallback('Nasi kotak rapat dan aqua galon'), '5900');
      expect(fallback('Ongkir JNE kirim pesanan'), '5500');
      expect(fallback('Token listrik PLN'), '5400');
      expect(fallback('Bayar BPJS kesehatan karyawan'), isNot('5500'));
    });

    test('kelompok beban tidak bocor ke akun pendapatan', () {
      final income = categoriesFor(TransactionType.income);
      final result = model.suggest('Beli indomie dan aqua', income);
      expect(result, isEmpty);
    });
  });

  test('trainCategoryClassifier hanya belajar dari transaksi disetujui', () {
    final model = trainCategoryClassifier([
      tx('Sewa gudang', '5300'),
      tx('Sewa ditolak', '5900', status: TransactionStatus.rejected),
      tx('Sewa menunggu', '5900', status: TransactionStatus.pending),
      tx('Pelunasan piutang', '1300', receivableId: 'r1'),
    ]);
    expect(model.trainingSize, 1);
  });

  group('Struk pemasukan', () {
    const notaPenjualan = '''
CV SINAR KRIYA NUSANTARA
Jl. Kenanga No. 8, Yogyakarta
Telp: 0274-551234
NOTA PENJUALAN
No. Nota: INV-2026-1207
Tanggal: 15/12/2026 14:05
Pelanggan: Toko Rahayu (reseller)
--------------------------------
Tas Anyaman Pandan     10 x 75.000   750.000
Dompet Batik Tulis     20 x 35.000   700.000
Taplak Meja Tenun       5 x 120.000  600.000
--------------------------------
SUBTOTAL                           2.050.000
DISKON RESELLER 5%                  -102.500
TOTAL PENJUALAN                 Rp 1.947.500
TRANSFER BCA                       1.947.500
Total Item: 35
Terima kasih atas pesanan Anda
Ikuti kami di @sinarkriya
''';

    const kwitansi = '''
STUDIO GRAFIKA KREASI
Jl. Dahlia No. 21, Semarang
KWITANSI
No. Kwitansi: KW-0412/XII/2026
Sudah terima dari: PT Boga Lestari
Untuk pembayaran: Jasa desain logo dan konsultasi branding (proyek tahap 1)
Terbilang: Tiga juta lima ratus ribu rupiah
JUMLAH  Rp 3.500.000
Semarang, 16 Desember 2026
''';

    final revenues = categoriesFor(TransactionType.income);
    final model = CategoryClassifier.train(const []);

    test('nota penjualan: pelanggan jadi pihak, barang jadi penjualan', () {
      final r = ReceiptParser.parse(notaPenjualan);
      expect(r.amount, 1947500);
      expect(r.date, DateTime.utc(2026, 12, 15));
      expect(r.merchant, 'CV SINAR KRIYA NUSANTARA');
      expect(r.customer, 'Toko Rahayu');
      expect(r.counterpartyFor(income: true), 'Toko Rahayu');
      expect(r.counterpartyFor(income: false), 'CV SINAR KRIYA NUSANTARA');
      expect(
        r.summaryFor(income: true),
        'Penjualan tas anyaman pandan, dompet batik tulis, taplak meja tenun',
      );
      expect(r.summary, startsWith('Belanja tas anyaman pandan'));
      final top = model.suggest(r.classifiableText, revenues).first;
      expect(top.account.code, '4100');
    });

    test('kwitansi jasa: penerima, tujuan pembayaran, bulan bernama', () {
      final r = ReceiptParser.parse(kwitansi);
      expect(r.amount, 3500000);
      expect(r.date, DateTime.utc(2026, 12, 16));
      expect(r.customer, 'PT Boga Lestari');
      expect(
        r.purpose,
        'Jasa desain logo dan konsultasi branding (proyek tahap 1)',
      );
      expect(r.summaryFor(income: true), r.purpose);
      final top = model.suggest(r.classifiableText, revenues).first;
      expect(top.account.code, '4200');
    });

    test('nama pelanggan di baris berikutnya dan pelanggan umum', () {
      expect(
        ReceiptParser.findCustomer(['Kepada Yth.', 'Bapak Andi Wijaya']),
        'Bapak Andi Wijaya',
      );
      expect(ReceiptParser.findCustomer(['Pelanggan: UMUM']), isNull);
      expect(ReceiptParser.findCustomer(['Customer: -']), isNull);
      // Kalimat layanan pelanggan bukan nama pelanggan.
      expect(
        ReceiptParser.findCustomer(['Customer service 0800-123-456']),
        isNull,
      );
      expect(ReceiptParser.findCustomer(['TERIMA KASIH']), isNull);
    });

    test('tanpa pelanggan: pihak pemasukan dibiarkan kosong', () {
      final r = ReceiptParser.parse('''
CV SINAR KRIYA NUSANTARA
15/12/2026
TOTAL 150.000
''');
      expect(r.counterpartyFor(income: true), isNull);
      expect(r.summaryFor(income: true), isNull);
      expect(
        r.summaryFor(income: false),
        'Belanja di CV SINAR KRIYA NUSANTARA',
      );
    });
  });
}
