import '../../chart_of_accounts/domain/chart_account.dart';

/// Cara bayar yang tertulis di struk, untuk memilih akun Kas/Bank.
enum PaymentMethodKind {
  cash('tunai'),
  bank('transfer/bank'),
  eWallet('e-wallet');

  const PaymentMethodKind(this.label);
  final String label;
}

/// Hasil deteksi cara bayar beserta kata yang menjadi buktinya.
class PaymentMethod {
  const PaymentMethod(this.kind, this.evidence);
  final PaymentMethodKind kind;

  /// Kata di struk yang menjadi dasar tebakan, mis. "dana" atau "tunai".
  final String evidence;

  /// Merek e-wallet yang dikenali.
  static const _eWalletBrands = [
    'shopee\\s?pay',
    'link\\s?aja',
    'go-?pay',
    'ovo',
    'dana',
    'sakuku',
    'isaku',
    'doku',
  ];

  /// Nama bank yang dikenali, untuk mencocokkan rekening seperti "Bank BCA".
  static const _bankNames = [
    'bca',
    'bri',
    'bni',
    'mandiri',
    'bsi',
    'btn',
    'cimb',
    'permata',
    'danamon',
    'maybank',
    'ocbc',
    'panin',
    'seabank',
  ];

  static final _eWalletBrand = RegExp(
    '\\b(${_eWalletBrands.join('|')})\\b',
  );
  static final _eWalletCue = RegExp(
    r'\be-?\s?wallet\b|\bdompet\s+digital\b|\bqris\b',
  );
  static final _bankName = RegExp('\\b(${_bankNames.join('|')})\\b');
  static final _bankCue = RegExp(
    r'\btransfer\b|\btrf\b|\bbank\b|\bdebit\b|\bedc\b|'
    r'\bvirtual\s+account\b|\brekening\b|\bm-?banking\b',
  );

  /// "Non tunai" bukan pembayaran tunai.
  static final _nonCash = RegExp(r'\bnon[\s-]?(tunai|cash)\b');
  static final _cash = RegExp(r'\btunai\b|\bcash\b|\bkembali(an)?\b');

  /// Baris ajakan/promosi, mis. "Bayar pakai OVO dapat cashback". Sengaja
  /// lebih sempit dari filter promosi [ReceiptParser] agar baris
  /// pembayaran seperti "QRIS 50.000" tidak ikut terbuang.
  static final _promotion = RegExp(
    r'gratis|promo|cashback|diskon|voucher|dapatkan|nikmati|kunjungi|'
    r'download|unduh|ikuti|follow|www\.|https?:',
  );

  /// Menebak cara bayar dari teks struk.
  ///
  /// Bila beberapa cara muncul, e-wallet dan bank didahulukan: struk
  /// non-tunai sering tetap mencetak "TUNAI 0" atau "KEMBALI 0",
  /// sedangkan struk tunai jarang menyebut bank atau e-wallet.
  static PaymentMethod? detect(String rawText) {
    final text = rawText
        .toLowerCase()
        .split(RegExp(r'\r?\n'))
        .where((line) => !_promotion.hasMatch(line))
        .join('\n');
    final wallet = _eWalletBrand.firstMatch(text) ?? _eWalletCue.firstMatch(text);
    if (wallet != null) {
      return PaymentMethod(PaymentMethodKind.eWallet, wallet.group(0)!);
    }
    final bank = _bankName.firstMatch(text) ?? _bankCue.firstMatch(text);
    if (bank != null) {
      return PaymentMethod(PaymentMethodKind.bank, bank.group(0)!);
    }
    final cash = _cash.firstMatch(text.replaceAll(_nonCash, ' '));
    if (cash != null) {
      return PaymentMethod(PaymentMethodKind.cash, cash.group(0)!);
    }
    return null;
  }

  /// Memilih akun Kas/Bank aktif dari [accounts] untuk cara bayar ini, atau
  /// null bila tidak ada yang cocok.
  ///
  /// Kas: kode 11xx. Bank dan e-wallet sama-sama 12xx, jadi dibedakan dari
  /// namanya: akun yang namanya memuat merek/kata e-wallet dianggap
  /// e-wallet. Akun yang namanya memuat kata bukti (mis. "DANA", "BCA")
  /// didahulukan; selain itu akun dengan kode terkecil.
  ChartAccount? pickAccount(Iterable<ChartAccount> accounts) {
    final candidates = accounts.where((a) {
      if (!a.isActive || !a.isPosting || a.type != AccountType.asset) {
        return false;
      }
      return switch (kind) {
        PaymentMethodKind.cash => a.code.startsWith('11'),
        PaymentMethodKind.bank =>
          a.code.startsWith('12') && !isEWalletAccount(a),
        PaymentMethodKind.eWallet =>
          a.code.startsWith('12') && isEWalletAccount(a),
      };
    }).toList()..sort((a, b) => a.code.compareTo(b.code));
    final word = RegExp(
      '\\b${RegExp.escape(evidence.toLowerCase())}\\b',
    );
    return candidates
            .where((a) => word.hasMatch(a.name.toLowerCase()))
            .firstOrNull ??
        // Tanpa nama yang cocok: akun umum ("Bank", "E-wallet") lebih aman
        // daripada rekening bermerek lain (mis. "DANA" untuk struk OVO).
        candidates.where((a) => !_namesBrand(a)).firstOrNull ??
        candidates.firstOrNull;
  }

  static bool _namesBrand(ChartAccount account) {
    final name = account.name.toLowerCase();
    return _eWalletBrand.hasMatch(name) || _bankName.hasMatch(name);
  }

  /// Rekening 12xx yang namanya menunjukkan e-wallet, mis. "E-wallet" atau
  /// "DANA Operasional".
  static bool isEWalletAccount(ChartAccount account) {
    final name = account.name.toLowerCase();
    return _eWalletBrand.hasMatch(name) || _eWalletCue.hasMatch(name);
  }
}
