/// Hasil pembacaan struk. Setiap field null bila tidak ditemukan dengan yakin.
class ParsedReceipt {
  const ParsedReceipt({
    required this.rawText,
    this.amount,
    this.date,
    this.merchant,
    this.customer,
    this.purpose,
    this.items = const [],
  });

  /// Teks mentah hasil OCR, dipakai juga sebagai masukan klasifikasi.
  final String rawText;

  /// Total belanja dalam Rupiah utuh.
  final int? amount;
  final DateTime? date;

  /// Penerbit struk (baris nama di kepala struk).
  final String? merchant;

  /// Pihak yang ditagih/membayar, dari baris seperti "Pelanggan: …",
  /// "Kepada Yth. …", atau "Sudah terima dari: …".
  final String? customer;

  /// Tujuan pembayaran dari baris "Untuk pembayaran: …" (kwitansi).
  final String? purpose;

  /// Nama barang/jasa yang dibeli, urut seperti di struk.
  final List<String> items;

  /// Keterangan singkat untuk transaksi pengeluaran, mis. "Belanja indomie
  /// goreng, aqua 600ml, dll". Null bila tidak ada isi yang bisa dipakai.
  String? get summary => summaryFor(income: false);

  /// Keterangan singkat sesuai jenis transaksi. Struk pemasukan diterbitkan
  /// perusahaan sendiri, jadi isinya penjualan, bukan belanja.
  String? summaryFor({required bool income}) {
    if (items.isNotEmpty) {
      final shown = items.take(3).map((i) => i.toLowerCase()).join(', ');
      final verb = income ? 'Penjualan' : 'Belanja';
      return items.length > 3 ? '$verb $shown, dll' : '$verb $shown';
    }
    if (purpose != null) return purpose;
    if (income) return customer == null ? null : 'Penerimaan dari $customer';
    return merchant == null ? null : 'Belanja di $merchant';
  }

  /// Pihak transaksi sesuai jenisnya. Pengeluaran: toko penerbit struk.
  /// Pemasukan: pelanggan yang tertulis di struk; penerbitnya adalah
  /// perusahaan sendiri sehingga tidak pernah dipakai.
  String? counterpartyFor({required bool income}) =>
      income ? customer : merchant;

  bool get isEmpty => amount == null && date == null && merchant == null;

  /// Teks struk tanpa baris promosi/footer, untuk klasifikasi kategori.
  String get classifiableText => ReceiptParser.withoutPromotions(rawText);
}

/// Mengekstrak nominal total, tanggal, dan nama toko dari teks struk.
///
/// Murni berbasis aturan (regex) agar bisa dites tanpa perangkat dan
/// hasilnya dapat dijelaskan. Semua hasil hanyalah saran: pengguna tetap
/// memeriksa form sebelum mengajukan transaksi.
abstract final class ReceiptParser {
  static ParsedReceipt parse(String text) {
    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((line) => line.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final merchant = findMerchant(lines);
    return ParsedReceipt(
      rawText: text,
      amount: findTotal(lines),
      date: findDate(lines),
      merchant: merchant,
      customer: findCustomer(lines),
      purpose: findPurpose(lines),
      items: findItems(lines, merchant: merchant),
    );
  }

  // -------------------------------------------------------------- promosi

  /// Baris promosi, ajakan, kontak layanan, dan sapaan di struk. Isinya
  /// bukan barang yang dibeli, mis. "GRATIS ONGKIR 1 JAM SAMPAI" di struk
  /// minimarket, sehingga tidak boleh memengaruhi kategori transaksi.
  static final _promotion = RegExp(
    r'gratis|\bfree\b|\bpromo\b|diskon|discount|\bhemat|voucher|kupon|undian|'
    r'dapatkan|nikmati|kunjungi|download|unduh|belanja\s*online|'
    r'pesan\s*antar|delivery|layanan\s*(konsumen|pelanggan)|'
    r'customer\s*(service|care)|call\s*cent(er|re)|kritik|saran|hubungi|'
    r'whatsapp|\bwa\b|\bsms\b|www\.|https?:|@\w|'
    r'\bfollow|\bikuti|\bscan\b|\bqr|syarat|ketentuan|s\s*&\s*k|'
    r'\bberlaku|\bmember|\bpoin\b|\bpoint|sampai\s*jumpa|terima\s*kasih|'
    r'thank|selamat\s*(datang|berbelanja)|\bklik|barang\s*yang\s*sudah',
    caseSensitive: false,
  );

  /// Membuang baris promosi dari [text]; baris lain dipertahankan urut.
  static String withoutPromotions(String text) => text
      .split(RegExp(r'\r?\n'))
      .where((line) => !_promotion.hasMatch(line))
      .join('\n');

  // ---------------------------------------------------------------- nominal

  /// Label total, urut dari yang paling meyakinkan.
  static final _totalLabels = <RegExp>[
    RegExp(r'grand\s*total'),
    RegExp(r'total\s*(bayar|belanja|tagihan|harga|pembayaran|akhir)'),
    RegExp(r'jumlah\s*(bayar|tagihan|total)'),
    RegExp(r'\b(total|jumlah|tagihan|netto|amount\s*due)\b'),
  ];

  /// Baris yang memuat angka tetapi bukan total (uang diterima, kembalian,
  /// subtotal, pajak, diskon, jumlah barang).
  static final _notTotal = RegExp(
    r'sub\s*-?\s*total|tunai|cash|kembali|change|diskon|discount|potongan|'
    r'hemat|ppn|pajak|tax|dpp|\bqty\b|\bitem|jml\s*item|total\s*item|'
    r'debit|kredit|credit|kartu|card|poin|point|bayar\s*:|dibayar',
  );

  /// Baris yang angkanya bukan uang (nomor telepon, NPWP, nomor struk).
  static final _noMoney = RegExp(
    r'telp|tlp|phone|hp\b|wa\b|npwp|no\.?\s*(struk|nota|trx|ref|faktur)|'
    r'kasir|cashier|\bid\b|nik',
  );

  static final _numberPattern = RegExp(
    r'(?<![\d.,])(?:rp\.?\s*)?(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)(?![\d.,]*\d)',
    caseSensitive: false,
  );

  /// Batas wajar satu transaksi struk: menghindari angka tanggal/jam.
  static const _minAmount = 100;
  static const _maxAmount = 999999999999;

  static int? findTotal(List<String> lines) {
    for (final label in _totalLabels) {
      for (var i = 0; i < lines.length; i++) {
        final lower = lines[i].toLowerCase();
        if (!label.hasMatch(lower) || _notTotal.hasMatch(lower)) continue;
        final here = _largestAmount(lines[i]);
        if (here != null) return here;
        // OCR sering memisahkan label dan nilainya ke baris berikutnya.
        if (i + 1 < lines.length &&
            !_notTotal.hasMatch(lines[i + 1].toLowerCase())) {
          final next = _largestAmount(lines[i + 1]);
          if (next != null) return next;
        }
      }
    }
    // Cadangan: angka uang terbesar di luar baris tunai/kembalian/dll.
    int? best;
    for (final line in lines) {
      final lower = line.toLowerCase();
      if (_notTotal.hasMatch(lower) || _noMoney.hasMatch(lower)) continue;
      if (_looksLikeDateOrTime(line)) continue;
      final value = _largestAmount(line, requireMoneyFormat: true);
      if (value != null && (best == null || value > best)) best = value;
    }
    return best;
  }

  static bool _looksLikeDateOrTime(String line) =>
      RegExp(r'\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}').hasMatch(line) ||
      RegExp(r'\b\d{1,2}:\d{2}').hasMatch(line);

  static int? _largestAmount(String line, {bool requireMoneyFormat = false}) {
    if (_looksLikeDateOrTime(line) && !line.toLowerCase().contains('rp')) {
      // Hapus bagian tanggal/jam agar tidak terbaca sebagai nominal.
      line = line
          .replaceAll(RegExp(r'\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}'), ' ')
          .replaceAll(RegExp(r'\b\d{1,2}:\d{2}(:\d{2})?'), ' ');
    }
    int? best;
    for (final match in _numberPattern.allMatches(line)) {
      final token = match.group(1)!;
      final hasRp = match.group(0)!.toLowerCase().startsWith('rp');
      final grouped = RegExp(r'[.,]\d{3}').hasMatch(token);
      if (requireMoneyFormat && !hasRp && !grouped) continue;
      final value = parseRupiah(token);
      if (value == null || value < _minAmount || value > _maxAmount) continue;
      if (best == null || value > best) best = value;
    }
    return best;
  }

  /// Mengubah teks angka gaya Indonesia/Inggris menjadi Rupiah utuh:
  /// `45.000` `45,000` `45.000,00` `45,000.00` `1.250.000` → integer.
  static int? parseRupiah(String raw) {
    var text = raw.replaceAll(RegExp(r'[^\d.,]'), '');
    if (text.isEmpty) return null;
    // Buang pecahan sen (1-2 digit setelah pemisah terakhir).
    final decimal = RegExp(r'[.,]\d{1,2}$');
    if (decimal.hasMatch(text)) {
      text = text.substring(0, text.length - decimal.stringMatch(text)!.length);
    }
    final digits = text.replaceAll(RegExp(r'[.,]'), '');
    if (digits.isEmpty || digits.length > 15) return null;
    return int.tryParse(digits);
  }

  // ---------------------------------------------------------------- tanggal

  static const _months = {
    'jan': 1,
    'januari': 1,
    'january': 1,
    'feb': 2,
    'februari': 2,
    'pebruari': 2,
    'february': 2,
    'mar': 3,
    'maret': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'mei': 5,
    'may': 5,
    'jun': 6,
    'juni': 6,
    'june': 6,
    'jul': 7,
    'juli': 7,
    'july': 7,
    'agu': 8,
    'agt': 8,
    'agus': 8,
    'agustus': 8,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'okt': 10,
    'oktober': 10,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'nopember': 11,
    'november': 11,
    'des': 12,
    'desember': 12,
    'dec': 12,
    'december': 12,
  };

  static DateTime? findDate(List<String> lines) {
    final numeric = RegExp(r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4}|\d{2})\b');
    final iso = RegExp(r'\b(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})\b');
    final named = RegExp(
      r'\b(\d{1,2})[\s\-]*([a-zA-Z]{3,9})\.?[\s\-,]*(\d{4}|\d{2})\b',
    );
    for (final line in lines) {
      final isoMatch = iso.firstMatch(line);
      if (isoMatch != null) {
        final date = _date(
          int.parse(isoMatch.group(1)!),
          int.parse(isoMatch.group(2)!),
          int.parse(isoMatch.group(3)!),
        );
        if (date != null) return date;
      }
      final numMatch = numeric.firstMatch(line);
      if (numMatch != null) {
        // Struk Indonesia memakai urutan hari/bulan/tahun.
        final date = _date(
          _year(numMatch.group(3)!),
          int.parse(numMatch.group(2)!),
          int.parse(numMatch.group(1)!),
        );
        if (date != null) return date;
      }
      for (final m in named.allMatches(line)) {
        final month = _months[m.group(2)!.toLowerCase()];
        if (month == null) continue;
        final date = _date(_year(m.group(3)!), month, int.parse(m.group(1)!));
        if (date != null) return date;
      }
    }
    return null;
  }

  static int _year(String raw) =>
      raw.length == 2 ? 2000 + int.parse(raw) : int.parse(raw);

  static DateTime? _date(int year, int month, int day) {
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1) {
      return null;
    }
    final date = DateTime.utc(year, month, day);
    // Menolak tanggal tak valid seperti 31/02 yang digulirkan DateTime.
    if (date.month != month || date.day != day) return null;
    return date;
  }

  // ----------------------------------------------------------------- barang

  /// Angka di akhir baris barang: jumlah ("2 x"), harga satuan, subtotal.
  static final _trailingNumbers = RegExp(
    r'(\s+(\d+\s*[x@]\s*)?(rp\.?\s*)?[\d.,]+)+\s*$',
    caseSensitive: false,
  );

  /// Baris barang: ada nama dan harga, sebelum baris total. Baris berlabel
  /// (memakai ":"), promosi, tanggal, dan kontak dilewati.
  static List<String> findItems(List<String> lines, {String? merchant}) {
    final items = <String>[];
    for (final line in lines) {
      final lower = line.toLowerCase();
      // Baris nama toko bisa memuat angka (mis. nomor SPBU), bukan barang.
      if (merchant != null && line.startsWith(merchant)) continue;
      if (_totalLabels.any((label) => label.hasMatch(lower))) break;
      if (line.contains(':') ||
          _notTotal.hasMatch(lower) ||
          _noMoney.hasMatch(lower) ||
          _promotion.hasMatch(line) ||
          _looksLikeDateOrTime(line) ||
          _largestAmount(line, requireMoneyFormat: true) == null) {
        continue;
      }
      final name = line.replaceAll(_trailingNumbers, '').trim();
      if (RegExp(r'[a-zA-Z]').allMatches(name).length < 3) continue;
      items.add(name.length > 40 ? name.substring(0, 40).trim() : name);
    }
    return items;
  }

  // ------------------------------------------------------------- nama toko

  static final _notMerchant = RegExp(
    r'^(struk|nota|receipt|invoice|faktur|kuitansi|kwitansi|bukti|selamat|'
    r'welcome|terima\s*kasih|thank)|jl\.?\s|jalan\s|telp|npwp|www\.|http|@|'
    r'kasir|cashier|tanggal|date|no\.',
    caseSensitive: false,
  );

  static String? findMerchant(List<String> lines) {
    for (final line in lines.take(5)) {
      final letters = RegExp(r'[a-zA-Z]').allMatches(line).length;
      if (letters < 3 || letters < line.length / 2) continue;
      if (_notMerchant.hasMatch(line)) continue;
      final cleaned = line.replaceAll(RegExp(r'[^\w\s&.\-]'), '').trim();
      if (cleaned.length < 3) continue;
      return cleaned.length > 60 ? cleaned.substring(0, 60) : cleaned;
    }
    return null;
  }

  // ------------------------------------------------------- pelanggan/tujuan

  /// Label pihak yang ditagih/membayar di nota penjualan, faktur, kwitansi.
  /// Grup 1: label, grup 2: pemisah, grup 3: isi.
  static final _customerLabel = RegExp(
    r'^((?:nama\s+)?(?:pelanggan|customer|konsumen|pembeli|klien|client|'
    r'bill\s*to|ditagihkan\s*(?:kepada|ke))|kepada(?:\s+yth)?|kpd|yth|'
    r'(?:sudah\s+|telah\s+)?(?:di)?terima\s+dari|received\s+from)'
    r'\s*\.?\s*([:\-]?)\s*(.*)$',
    caseSensitive: false,
  );

  /// Label yang wajar ditulis tanpa titik dua ("Kepada Yth. …",
  /// "Sudah terima dari …"). Label lain wajib memakai ":" agar kalimat
  /// seperti "Customer service 0800…" tidak terbaca sebagai pelanggan.
  static final _labelWithoutColon = RegExp(
    r'^(kepada|kpd|yth|sudah|telah|diterima|terima|received)',
    caseSensitive: false,
  );

  /// Isian pelanggan yang bukan nama pihak.
  static final _anonymousCustomer = RegExp(
    r'^(umum|cash|tunai|general|walk\s*-?\s*in|guest|-+|\.+)$',
    caseSensitive: false,
  );

  static String? findCustomer(List<String> lines) {
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final match = _customerLabel.firstMatch(line);
      if (match == null || _promotion.hasMatch(line)) continue;
      if (match.group(2)!.isEmpty &&
          !_labelWithoutColon.hasMatch(match.group(1)!)) {
        continue;
      }
      var value = match.group(3)!.trim();
      // "Kepada Yth." dengan nama di baris berikutnya.
      if (value.isEmpty &&
          i + 1 < lines.length &&
          !lines[i + 1].contains(':')) {
        value = lines[i + 1];
      }
      value = value
          .replaceAll(RegExp(r'\s*\([^)]*\)\s*$'), '')
          .replaceAll(RegExp(r'^[\s:.\-]+|[\s:.\-,]+$'), '')
          .trim();
      if (_anonymousCustomer.hasMatch(value)) continue;
      if (RegExp(r'[a-zA-Z]').allMatches(value).length < 3) continue;
      return value.length > 60 ? value.substring(0, 60).trim() : value;
    }
    return null;
  }

  /// Label tujuan pembayaran di kwitansi.
  static final _purposeLabel = RegExp(
    r'^(?:untuk\s+pembayaran|guna\s+membayar|untuk\s+keperluan|untuk|'
    r'keperluan|perihal|keterangan|uraian|deskripsi|description)'
    r'\s*[:\-]\s*(.+)$',
    caseSensitive: false,
  );

  static String? findPurpose(List<String> lines) {
    for (final line in lines) {
      final match = _purposeLabel.firstMatch(line);
      if (match == null) continue;
      final value = match.group(1)!.trim();
      if (RegExp(r'[a-zA-Z]').allMatches(value).length < 3) continue;
      final text = value[0].toUpperCase() + value.substring(1);
      return text.length > 100 ? text.substring(0, 100).trim() : text;
    }
    return null;
  }
}
