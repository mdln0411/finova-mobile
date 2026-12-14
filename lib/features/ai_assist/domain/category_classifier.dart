import 'dart:math' as math;

import '../../chart_of_accounts/domain/chart_account.dart';

/// Satu contoh latih: teks transaksi beserta kode akun kategori yang
/// akhirnya dipilih manusia (diambil dari transaksi yang sudah disetujui).
class LabeledText {
  const LabeledText(this.text, this.categoryCode);
  final String text;
  final String categoryCode;
}

enum SuggestionSource {
  history('riwayat transaksi'),
  keyword('kata kunci'),
  combined('riwayat + kata kunci');

  const SuggestionSource(this.label);
  final String label;
}

/// Saran kategori beserta tingkat keyakinan (0..1) dan alasannya.
class CategorySuggestion {
  const CategorySuggestion({
    required this.account,
    required this.confidence,
    required this.source,
    required this.evidence,
  });
  final ChartAccount account;
  final double confidence;
  final SuggestionSource source;

  /// Kata pada teks yang membuat kategori ini dipilih.
  final List<String> evidence;

  int get percent => (confidence * 100).round();
}

/// Pengklasifikasi kategori transaksi (hibrida):
///
/// 1. **Multinomial Naive Bayes** yang dilatih dari riwayat transaksi
///    perusahaan sendiri, sehingga belajar kebiasaan pencatatan tiap usaha.
/// 2. **Kamus kata kunci** untuk perusahaan baru yang belum punya riwayat
///    (cold start), ditambah kata dari nama akun itu sendiri.
///
/// Kedua skor digabung menjadi distribusi peluang atas kategori yang sah.
class CategoryClassifier {
  CategoryClassifier._(
    this._docCount,
    this._tokenCount,
    this._totalTokens,
    this._vocabulary,
    this._totalDocs,
  );

  /// Melatih model dari [examples]. Murah: cukup dibuat ulang setiap form
  /// dibuka karena data per perusahaan kecil.
  factory CategoryClassifier.train(Iterable<LabeledText> examples) {
    final docCount = <String, int>{};
    final tokenCount = <String, Map<String, int>>{};
    final totalTokens = <String, int>{};
    final vocabulary = <String>{};
    var totalDocs = 0;
    for (final example in examples) {
      final tokens = tokenize(example.text);
      if (tokens.isEmpty) continue;
      totalDocs++;
      final code = example.categoryCode;
      docCount[code] = (docCount[code] ?? 0) + 1;
      final counts = tokenCount.putIfAbsent(code, () => {});
      for (final token in tokens) {
        counts[token] = (counts[token] ?? 0) + 1;
        totalTokens[code] = (totalTokens[code] ?? 0) + 1;
        vocabulary.add(token);
      }
    }
    return CategoryClassifier._(
      docCount,
      tokenCount,
      totalTokens,
      vocabulary,
      totalDocs,
    );
  }

  final Map<String, int> _docCount;
  final Map<String, Map<String, int>> _tokenCount;
  final Map<String, int> _totalTokens;
  final Set<String> _vocabulary;
  final int _totalDocs;

  /// Banyak contoh latih yang dipakai.
  int get trainingSize => _totalDocs;

  /// Bobot riwayat saat digabung dengan kata kunci.
  static const _historyWeight = 0.7;

  /// Mengembalikan maksimal [limit] saran untuk [text], terurut dari yang
  /// paling yakin. [candidates] adalah akun kategori yang sah untuk jenis
  /// transaksi saat ini; kategori di luar daftar ini tidak pernah disarankan.
  List<CategorySuggestion> suggest(
    String text,
    List<ChartAccount> candidates, {
    int limit = 3,
  }) {
    if (candidates.isEmpty) return const [];
    final tokens = tokenize(text);
    if (tokens.isEmpty) return const [];
    final history = _naiveBayes(tokens, candidates);
    final keywords = _keywordScores(text, tokens, candidates);

    final Map<String, double> scores;
    final SuggestionSource source;
    if (history != null && keywords != null) {
      scores = {
        for (final account in candidates)
          account.code:
              _historyWeight * (history.scores[account.code] ?? 0) +
              (1 - _historyWeight) * (keywords.scores[account.code] ?? 0),
      };
      source = SuggestionSource.combined;
    } else if (history != null) {
      scores = history.scores;
      source = SuggestionSource.history;
    } else if (keywords != null) {
      scores = keywords.scores;
      source = SuggestionSource.keyword;
    } else {
      return const [];
    }

    final ranked = candidates.where((a) => (scores[a.code] ?? 0) > 0).toList()
      ..sort((a, b) => scores[b.code]!.compareTo(scores[a.code]!));
    return [
      for (final account in ranked.take(limit))
        CategorySuggestion(
          account: account,
          confidence: scores[account.code]!,
          source: source,
          evidence: {
            ...?history?.evidence[account.code],
            ...?keywords?.evidence[account.code],
          }.take(4).toList(),
        ),
    ];
  }

  /// Posterior Naive Bayes (Laplace smoothing). Null bila tidak ada kata
  /// yang pernah dilihat saat latihan: tanpa bukti, model hanya akan
  /// menebak kategori terbanyak, dan itu bukan saran yang jujur.
  _Scores? _naiveBayes(List<String> tokens, List<ChartAccount> candidates) {
    final trained = candidates
        .where((a) => (_docCount[a.code] ?? 0) > 0)
        .toList();
    if (trained.isEmpty) return null;
    final known = tokens.where(_vocabulary.contains).toList();
    if (known.isEmpty) return null;

    final trainedDocs = trained.fold<int>(
      0,
      (sum, a) => sum + _docCount[a.code]!,
    );
    final vocabSize = _vocabulary.length;
    final logScores = <String, double>{};
    final evidence = <String, List<String>>{};
    for (final account in trained) {
      final code = account.code;
      final counts = _tokenCount[code]!;
      final total = _totalTokens[code]!;
      var log = math.log(_docCount[code]! / trainedDocs);
      for (final token in known) {
        log += math.log(((counts[token] ?? 0) + 1) / (total + vocabSize));
        if ((counts[token] ?? 0) > 0) {
          (evidence[code] ??= []).add(token);
        }
      }
      logScores[code] = log;
    }
    // Softmax yang stabil secara numerik.
    final maxLog = logScores.values.reduce(math.max);
    final exp = {
      for (final e in logScores.entries) e.key: math.exp(e.value - maxLog),
    };
    final sum = exp.values.fold<double>(0, (a, b) => a + b);
    return _Scores(
      {for (final e in exp.entries) e.key: e.value / sum},
      {for (final e in evidence.entries) e.key: e.value.toSet().toList()},
    );
  }

  _Scores? _keywordScores(
    String text,
    List<String> tokens,
    List<ChartAccount> candidates,
  ) {
    final normalized = ' ${tokenize(text, keepStopwords: true).join(' ')} ';
    final tokenSet = tokens.toSet();
    final hits = <String, double>{};
    final evidence = <String, List<String>>{};
    for (final account in candidates) {
      final words = <String>{
        ...?categoryKeywords[account.code],
        // Kata dari nama akun, mis. "Beban sewa" → "sewa", supaya akun
        // buatan perusahaan sendiri juga bisa disarankan.
        ...tokenize(account.name)
            .where((w) => !_genericAccountWords.contains(w)),
      };
      for (final word in words) {
        final matched = word.contains(' ')
            ? normalized.contains(' $word ')
            : tokenSet.contains(word);
        if (!matched) continue;
        // Frasa lebih spesifik daripada satu kata.
        hits[account.code] =
            (hits[account.code] ?? 0) + (word.contains(' ') ? 2 : 1);
        (evidence[account.code] ??= []).add(word);
      }
    }
    if (hits.isEmpty) return null;
    final total = hits.values.fold<double>(0, (a, b) => a + b);
    return _Scores({
      for (final e in hits.entries) e.key: e.value / total,
    }, evidence);
  }

  /// Memecah teks menjadi kata kecil tanpa angka, tanda baca, dan kata umum.
  static List<String> tokenize(String text, {bool keepStopwords = false}) =>
      text
          .toLowerCase()
          .split(RegExp(r'[^a-z0-9]+'))
          .where(
            (w) =>
                w.length >= 2 &&
                !RegExp(r'^\d+$').hasMatch(w) &&
                (keepStopwords || !_stopwords.contains(w)),
          )
          .toList();

  static const _genericAccountWords = {
    'beban',
    'pendapatan',
    'lainnya',
    'lain',
    'usaha',
    'bank',
    'harga',
    'pokok',
    'penjualan',
  };

  static const _stopwords = {
    'dan',
    'di',
    'ke',
    'dari',
    'yang',
    'untuk',
    'dengan',
    'atau',
    'pada',
    'ini',
    'itu',
    'oleh',
    'per',
    'the',
    'of',
    'and',
    'for',
    'pt',
    'cv',
    'tbk',
    'ud',
    'toko',
    'rp',
    'idr',
    'total',
    'subtotal',
    'jumlah',
    'bayar',
    'tunai',
    'cash',
    'kembali',
    'kembalian',
    'kasir',
    'cashier',
    'struk',
    'nota',
    'no',
    'tgl',
    'tanggal',
    'jam',
    'qty',
    'pcs',
    'item',
    'harga',
    'terima',
    'kasih',
    'thank',
    'you',
    'telp',
    'jl',
    'npwp',
    'ppn',
    'pajak',
    'diskon',
    'disc',
    'kode',
    'member',
    'poin',
    'ref',
  };

  /// Kamus kata kunci untuk COA bawaan (lihat `default_chart_of_accounts`).
  /// Frasa ditulis dengan spasi dan dicocokkan sebagai frasa utuh.
  static const categoryKeywords = <String, List<String>>{
    // Pendapatan
    '4100': [
      'penjualan',
      'jual',
      'terjual',
      'pesanan',
      'order',
      'omzet',
      'omset',
      'produk',
      'barang dagang',
    ],
    '4200': [
      'jasa',
      'servis',
      'service',
      'konsultasi',
      'fee',
      'komisi',
      'honor',
      'pelatihan',
      'desain',
      'perbaikan',
    ],
    '4900': ['bunga', 'cashback', 'hadiah', 'refund', 'hibah', 'donasi'],
    // Beban
    '5100': [
      'kulakan',
      'grosir',
      'bahan',
      'bahan baku',
      'stok',
      'restock',
      'persediaan',
      'supplier',
      'pemasok',
      'pembelian barang',
    ],
    '5200': [
      'gaji',
      'upah',
      'lembur',
      'thr',
      'insentif',
      'bonus',
      'karyawan',
      'pegawai',
      'honorarium',
    ],
    '5300': ['sewa', 'kontrakan', 'rental', 'kos', 'ruko', 'gedung'],
    '5400': [
      'listrik',
      'pln',
      'token listrik',
      'pdam',
      'tagihan air',
      'internet',
      'wifi',
      'indihome',
      'telkom',
      'biznet',
      'first media',
      'pulsa',
      'telepon',
      'kuota',
      'gas',
      'lpg',
      'elpiji',
    ],
    '5500': [
      'bensin',
      'bbm',
      'pertamina',
      'spbu',
      'pertalite',
      'pertamax',
      'solar',
      'shell',
      'tol',
      'etoll',
      'parkir',
      'grab',
      'gojek',
      'gocar',
      'goride',
      'ojek',
      'ojol',
      'maxim',
      'taksi',
      'taxi',
      'bluebird',
      'kereta',
      'krl',
      'kai',
      'tiket',
      'travel',
      'ongkir',
      'ongkos kirim',
      'jne',
      'jnt',
      'sicepat',
      'kurir',
    ],
    '5600': [
      'admin',
      'administrasi',
      'biaya admin',
      'biaya transfer',
      'transfer fee',
      'provisi',
      'materai',
      'meterai',
    ],
    '5900': ['atk', 'alat tulis', 'fotokopi', 'konsumsi', 'snack', 'makan'],
  };
}

class _Scores {
  const _Scores(this.scores, this.evidence);
  final Map<String, double> scores;
  final Map<String, List<String>> evidence;
}
