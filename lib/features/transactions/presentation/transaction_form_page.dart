import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/motion.dart';
import '../../ai_assist/application/transaction_ai_assist.dart';
import '../../ai_assist/data/receipt_text_reader.dart';
import '../../ai_assist/domain/category_classifier.dart';
import '../../ai_assist/domain/payment_method.dart';
import '../../ai_assist/domain/receipt_direction.dart';
import '../../ai_assist/domain/receipt_parser.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../chart_of_accounts/domain/chart_account.dart';
import '../../cost_centers/domain/cost_center.dart';
import '../application/transactions_controller.dart';
import '../domain/finance_transaction.dart';
import '../domain/transaction_receipt.dart';
import 'widgets/receipt_viewer.dart';
import '../../../core/widgets/squircle_icon_badge.dart';
import '../../../core/constants/app_icons.dart';

/// Form tambah/edit transaksi. `existing == null` berarti transaksi baru.
class TransactionFormPage extends StatefulWidget {
  const TransactionFormPage({
    super.key,
    required this.controller,
    required this.accounts,
    required this.bookkeepingStartDate,
    this.costCenters = const [],
    this.existing,
    this.textReader,
    this.companyName = '',
  });
  final TransactionsController controller;

  /// Nama perusahaan, untuk menebak jenis transaksi dari penerbit struk.
  final String companyName;
  final List<ChartAccount> accounts;
  final DateTime bookkeepingStartDate;
  final List<CostCenter> costCenters;
  final FinanceTransaction? existing;

  /// OCR struk; null = ML Kit di perangkat.
  final ReceiptTextReader? textReader;

  @override
  State<TransactionFormPage> createState() => _TransactionFormPageState();
}

// State form transaksi: menyimpan isian kolom, foto struk, hasil OCR, dan saran kategori dari AI.
class _TransactionFormPageState extends State<TransactionFormPage> {
  late final _id = widget.existing?.id ?? widget.controller.newTransactionId();
  late TransactionType _type = widget.existing?.type ?? TransactionType.expense;
  late final _amount = TextEditingController(
    text: widget.existing == null ? '' : widget.existing!.amount.toString(),
  );
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final _counterparty = TextEditingController(
    text: widget.existing?.counterparty ?? '',
  );
  late DateTime _date = widget.existing?.date ?? dateOnly(DateTime.now());
  late String? _cash = widget.existing?.cashAccountId;
  late String? _category = widget.existing?.categoryAccountId;
  late String? _costCenter = widget.existing?.costCenterId;

  /// Foto baru yang dipilih; null = tidak mengganti.
  ReceiptImage? _receipt;

  /// Foto lama dihapus pengguna saat edit.
  bool _removeReceipt = false;
  bool _picking = false;
  String? _error;

  /// Classifier kategori yang belajar dari transaksi disetujui perusahaan.
  late final _classifier = trainCategoryClassifier(
    widget.controller.transactions,
  );
  late final _reader = widget.textReader ?? MlKitReceiptTextReader();

  /// Teks hasil OCR foto bukti terakhir; ikut dipakai untuk klasifikasi.
  String _ocrText = '';
  bool _reading = false;
  String? _aiNotice;

  /// Kategori yang terakhir diisi otomatis oleh AI (untuk penanda di form).
  String? _aiCategory;

  /// Hasil OCR terakhir, disimpan agar keterangan dan pihak transaksi bisa
  /// disesuaikan ulang bila jenis transaksi diganti setelah foto dibaca.
  ParsedReceipt? _parsed;

  /// Nilai yang terakhir diisi AI; bila pengguna belum mengubahnya, nilai ini
  /// boleh diganti saat jenis transaksi berubah.
  String? _aiDescription;
  String? _aiCounterparty;

  /// Tanggal sudah dipilih manual: OCR tidak boleh menimpanya.
  bool _dateTouched = false;

  /// Jenis transaksi sudah dipilih manual (atau transaksi lama diedit):
  /// AI hanya memberi peringatan, tidak mengganti jenisnya.
  late bool _typeTouched = widget.existing != null;

  /// Tebakan jenis transaksi dari struk terakhir.
  ReceiptDirection? _direction;

  /// Cara bayar menurut struk terakhir (tunai, bank, atau e-wallet).
  PaymentMethod? _payment;

  /// Kategori hanya diisi otomatis bila AI cukup yakin; di bawah ini
  /// pengguna cukup melihat chip saran.
  static const _autoFillThreshold = 0.5;

  bool get _hasSavedReceipt =>
      (widget.existing?.hasReceipt ?? false) && !_removeReceipt;

  /// Cost center aktif, ditambah yang sudah terpilih walau kini nonaktif.
  List<CostCenter> get _costCenterOptions => widget.costCenters
      .where((c) => c.isActive || c.id == widget.existing?.costCenterId)
      .toList();

  // True jika transaksi ini adalah penerimaan pembayaran piutang (kategorinya dikunci ke akun Piutang).
  bool get _isReceivablePayment => widget.existing?.receivableId != null;

  // Pilihan akun kas/bank aktif, dan pilihan kategori yang sesuai jenis transaksi (pemasukan/pengeluaran).
  List<ChartAccount> get _cashAccounts =>
      widget.accounts.where((a) => isCashBankAccount(a) && a.isActive).toList();
  List<ChartAccount> get _categories => widget.accounts
      .where(
        (account) => _isReceivablePayment
            ? account.code == '1300' &&
                  account.type == AccountType.asset &&
                  account.isPosting &&
                  account.isActive
            : isCategoryAccount(account, _type),
      )
      .toList();

  // Bersihkan semua TextEditingController.
  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _counterparty.dispose();
    super.dispose();
  }

  // Pilih tanggal transaksi; tandai bahwa tanggal dipilih manual.
  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final first = dateOnly(widget.bookkeepingStartDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(first) ? first : _date,
      firstDate: first.isAfter(today) ? today : first,
      lastDate: today,
    );
    if (picked != null) {
      setState(() {
        _date = dateOnly(picked);
        _dateTouched = true;
      });
    }
  }

  // Ambil foto struk (diperkecil & dikompres), validasi ukurannya, lalu jalankan OCR.
  Future<void> _pickReceipt(ImageSource source) async {
    setState(() => _picking = true);
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: ReceiptLimits.maxDimension,
        maxHeight: ReceiptLimits.maxDimension,
        imageQuality: ReceiptLimits.imageQuality,
      );
      if (file == null) return;
      final Uint8List bytes = await file.readAsBytes();
      final (receipt, error) = ReceiptImage.fromBytes(bytes);
      if (!mounted) return;
      setState(() {
        _error = error;
        if (receipt != null) {
          _receipt = receipt;
          _removeReceipt = false;
        }
      });
      if (receipt != null) unawaited(_readReceipt(file.path));
    } on PlatformException {
      if (mounted) {
        setState(
          () => _error =
              'Kamera/galeri tidak dapat dibuka. Periksa izin aplikasi.',
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  // Saran kategori dari classifier berdasarkan keterangan, pihak transaksi, dan teks OCR.
  List<CategorySuggestion> get _suggestions => _isReceivablePayment
      ? const []
      : _classifier.suggest(
          '${_description.text}\n${_counterparty.text}\n$_ocrText',
          _categories,
        );

  // Validasi tanggal: tidak boleh di masa depan dan tidak sebelum tanggal mulai pembukuan.
  bool _dateAllowed(DateTime date) =>
      !date.isAfter(dateOnly(DateTime.now())) &&
      !date.isBefore(dateOnly(widget.bookkeepingStartDate));

  /// OCR foto bukti lalu isi field yang masih kosong. Hasil AI hanya saran:
  /// tidak pernah menimpa isian pengguna dan transaksi tetap perlu approval.
  Future<void> _readReceipt(String path) async {
    if (!_reader.isSupported) {
      setState(
        () => _aiNotice = 'Baca struk otomatis hanya tersedia di Android/iOS.',
      );
      return;
    }
    setState(() {
      _reading = true;
      _aiNotice = null;
    });
    try {
      final text = await _reader.read(path);
      if (!mounted) return;
      final parsed = ReceiptParser.parse(text);
      final filled = <String>[];
      setState(() {
        _ocrText = parsed.classifiableText;
        _direction = _isReceivablePayment
            ? null
            : ReceiptDirection.detect(parsed, companyName: widget.companyName);
        final direction = _direction;
        if (direction != null && direction.type != _type && !_typeTouched) {
          // Sebelum mengisi field lain, agar keterangan, pihak transaksi,
          // dan kategori langsung disusun untuk jenis yang benar.
          _type = direction.type;
          _category = null;
          filled.add('jenis (${direction.type.label})');
        }
        final amount = parsed.amount;
        if (amount != null &&
            amount <= TransactionLimits.maxAmount &&
            _amount.text.trim().isEmpty) {
          _amount.text = '$amount';
          filled.add('nominal');
        }
        final date = parsed.date;
        if (date != null && !_dateTouched && _dateAllowed(date)) {
          _date = date;
          filled.add('tanggal');
        }
        _parsed = parsed;
        _payment = PaymentMethod.detect(text);
        if (_cash == null && _receiptCashAccount != null) {
          _cash = _receiptCashAccount!.code;
          filled.add('akun ${_payment!.kind.label}');
        }
        if (_description.text.trim().isEmpty && _fillDescription(parsed)) {
          filled.add('keterangan');
        }
        if (_counterparty.text.trim().isEmpty && _fillCounterparty(parsed)) {
          filled.add('pihak transaksi');
        }
        if (_fillCategory()) filled.add('kategori');
        _aiNotice = _receiptNotice(parsed, filled);
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _aiNotice = 'Struk tidak dapat dibaca. Isi form secara manual.',
        );
      }
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  // True jika jenis transaksi yang dipilih adalah pemasukan.
  bool get _isIncome => _type == TransactionType.income;

  /// Jenis menurut struk yang berbeda dari jenis terpilih.
  ReceiptDirection? get _receiptType {
    final direction = _direction;
    return direction == null || direction.type == _type ? null : direction;
  }

  /// Nominal struk yang berbeda dari isian; null bila cocok atau tak terbaca.
  int? get _receiptAmount {
    final amount = _parsed?.amount;
    if (amount == null || amount > TransactionLimits.maxAmount) return null;
    final typed = int.tryParse(_amount.text.trim());
    return typed == null || typed == amount ? null : amount;
  }

  /// Akun Kas/Bank yang cocok dengan cara bayar di struk; null bila cara
  /// bayar tidak terbaca atau tidak ada akun yang cocok.
  ChartAccount? get _receiptCashAccount => _payment?.pickAccount(_cashAccounts);

  /// Akun dari struk yang berbeda dari akun terpilih.
  ChartAccount? get _receiptCashHint {
    final account = _receiptCashAccount;
    return account == null || account.code == _cash ? null : account;
  }

  /// Tanggal struk yang berbeda dari tanggal terpilih.
  DateTime? get _receiptDate {
    final date = _parsed?.date;
    if (date == null || !_dateAllowed(date)) return null;
    return dateOnly(date) == _date ? null : dateOnly(date);
  }

  /// Pihak transaksi dari struk yang berbeda dari isian pengguna.
  String? get _receiptCounterparty {
    final party = _parsed?.counterpartyFor(income: _isIncome);
    if (party == null) return null;
    final value = party.length > TransactionLimits.maxCounterparty
        ? party.substring(0, TransactionLimits.maxCounterparty)
        : party;
    final typed = _counterparty.text.trim();
    if (typed.isEmpty || typed.toLowerCase() == value.toLowerCase()) {
      return null;
    }
    return value;
  }

  /// Ringkasan hasil baca struk: apa yang diisi dan apa yang tidak cocok
  /// dengan isian pengguna (isian pengguna tidak pernah ditimpa).
  String _receiptNotice(ParsedReceipt parsed, List<String> filled) {
    final mismatched = [
      if (_receiptType != null) 'jenis',
      if (_receiptAmount != null) 'nominal',
      if (_receiptDate != null) 'tanggal',
      if (_receiptCounterparty != null) 'pihak transaksi',
      if (_receiptCashHint != null) 'akun Kas/Bank',
    ];
    final parts = <String>[
      if (filled.isNotEmpty) 'AI mengisi ${filled.join(', ')} dari struk.',
      if (_direction case final direction?
          when filled.any((f) => f.startsWith('jenis')))
        'Dipilih ${direction.type.label} karena ${direction.reason}.',
      if (mismatched.isNotEmpty)
        '${_capitalize(mismatched.join(', '))} berbeda dari struk; '
            'lihat saran di bawah kolomnya.',
    ];
    if (parts.isEmpty) {
      final readable =
          parsed.amount != null ||
          parsed.date != null ||
          parsed.counterpartyFor(income: _isIncome) != null;
      return readable
          ? 'Struk terbaca dan cocok dengan isian Anda.'
          : 'Struk terbaca, tetapi tidak ada data yang bisa diisi otomatis.';
    }
    return '${parts.join(' ')} Periksa kembali sebelum mengajukan.';
  }

  // Ubah huruf pertama menjadi kapital.
  static String _capitalize(String text) =>
      text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

  /// Mengisi keterangan dari [parsed] sesuai jenis transaksi.
  bool _fillDescription(ParsedReceipt parsed) {
    final summary = parsed.summaryFor(income: _isIncome);
    if (summary == null) return false;
    _description.text = summary.length > TransactionLimits.maxDescription
        ? summary.substring(0, TransactionLimits.maxDescription)
        : summary;
    _aiDescription = _description.text;
    return true;
  }

  /// Pengeluaran: toko penerbit struk. Pemasukan: pelanggan di struk, karena
  /// penerbit struk pemasukan adalah perusahaan sendiri.
  bool _fillCounterparty(ParsedReceipt parsed) {
    final party = parsed.counterpartyFor(income: _isIncome);
    if (party == null) return false;
    _counterparty.text = party.length > TransactionLimits.maxCounterparty
        ? party.substring(0, TransactionLimits.maxCounterparty)
        : party;
    _aiCounterparty = _counterparty.text;
    return true;
  }

  /// Mengisi kategori bila belum dipilih dan AI cukup yakin.
  bool _fillCategory() {
    if (_categories.any((a) => a.code == _category)) return false;
    final top = _suggestions.firstOrNull;
    if (top == null || top.confidence < _autoFillThreshold) return false;
    _category = top.account.code;
    _aiCategory = top.account.code;
    return true;
  }

  /// Jenis transaksi diganti: isian AI dari struk yang belum diubah pengguna
  /// disusun ulang mengikuti jenis baru. Isian pengguna tidak disentuh.
  void _changeType(TransactionType type) => setState(() {
    _type = type;
    _category = null;
    final parsed = _parsed;
    if (parsed == null) return;
    if (_description.text == _aiDescription) {
      _description.clear();
      _aiDescription = null;
      _fillDescription(parsed);
    }
    if (_counterparty.text == _aiCounterparty) {
      _counterparty.clear();
      _aiCounterparty = null;
      _fillCounterparty(parsed);
    }
    _fillCategory();
  });

  // Hapus foto struk beserta hasil OCR-nya.
  void _clearReceipt() => setState(() {
    _receipt = null;
    _parsed = null;
    _direction = null;
    _payment = null;
    _ocrText = '';
    _aiNotice = null;
    if (widget.existing?.hasReceipt ?? false) _removeReceipt = true;
  });

  // Simpan: susun TransactionDraft, validasi (nominal, tanggal, akun), lalu simpan dengan status pending menunggu approval.
  Future<void> _submit() async {
    final draft = TransactionDraft(
      type: _type,
      amount: int.tryParse(_amount.text) ?? 0,
      date: _date,
      description: _description.text,
      counterparty: _counterparty.text,
      cashAccountId: _cash ?? '',
      categoryAccountId: _category ?? '',
      receivableId: widget.existing?.receivableId,
      costCenterId: _costCenterOptions.any((c) => c.id == _costCenter)
          ? _costCenter
          : null,
      hasReceipt: _receipt != null || _hasSavedReceipt,
    );
    final error = draft.validate(
      accounts: widget.accounts,
      bookkeepingStartDate: widget.bookkeepingStartDate,
    );
    setState(() => _error = error);
    if (error != null) return;
    final existing = widget.existing;
    final ok = existing == null
        ? await widget.controller.create(_id, draft, receipt: _receipt)
        : await widget.controller.update(
            existing,
            draft,
            receipt: _receipt,
            removeReceipt: _removeReceipt,
          );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = widget.controller.actionError);
    }
  }

  // Susunan form: jenis transaksi, foto struk, nominal, tanggal, keterangan, akun kas/bank, kategori, cost center, tombol simpan.
  @override
  Widget build(BuildContext context) {
    final amount = int.tryParse(_amount.text);
    final suggestions = _suggestions;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null ? 'Tambah transaksi' : 'Edit transaksi',
        ),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final busy = widget.controller.busy;
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                if (_error != null) AuthMessage(message: _error!),
                SegmentedButton<TransactionType>(
                  segments: [
                    for (final type in TransactionType.values)
                      ButtonSegment(value: type, label: Text(type.label)),
                  ],
                  selected: {_type},
                  onSelectionChanged: busy || _isReceivablePayment
                      ? null
                      : (value) {
                          _typeTouched = true;
                          _changeType(value.first);
                        },
                ),
                if (_receiptType case final direction?)
                  _ReceiptHint(
                    key: const ValueKey('receipt-hint-type'),
                    prefix: 'Struk ini tampaknya ',
                    value: '${direction.type.label}: ${direction.reason}',
                    warning: true,
                    actionLabel: 'Ganti',
                    onApply: busy ? null : () => _changeType(direction.type),
                  ),
                const SizedBox(height: 16),
                FadeSlideIn(
                  child: _AmountCard(
                    type: _type,
                    child: TextField(
                      controller: _amount,
                      enabled: !busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(15),
                      ],
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Nominal (Rp)',
                        helperText: amount == null
                            ? null
                            : formatRupiah(amount),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                if (_receiptAmount case final suggested?)
                  _ReceiptHint(
                    key: const ValueKey('receipt-hint-amount'),
                    value: formatRupiah(suggested),
                    onApply: busy
                        ? null
                        : () => setState(() => _amount.text = '$suggested'),
                  ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: busy ? null : _pickDate,
                  icon: const Icon(Icons.event_rounded),
                  label: Text('Tanggal: ${formatShortDate(_date)}'),
                ),
                if (_receiptDate case final suggested?)
                  _ReceiptHint(
                    key: const ValueKey('receipt-hint-date'),
                    value: formatShortDate(suggested),
                    onApply: busy
                        ? null
                        : () => setState(() {
                            _date = suggested;
                            _dateTouched = true;
                          }),
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: _description,
                  enabled: !busy,
                  maxLength: TransactionLimits.maxDescription,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan',
                    helperText:
                        'Transaksi apa yang dilakukan, mis. belanja jajan '
                        'untuk rapat.',
                    helperMaxLines: 2,
                    prefixIcon: Icon(Icons.notes_rounded),
                  ),
                  // Saran kategori diperbarui sambil mengetik.
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('counterparty'),
                  controller: _counterparty,
                  enabled: !busy,
                  maxLength: TransactionLimits.maxCounterparty,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Pihak transaksi (opsional)',
                    helperText:
                        'Nama toko, instansi, atau usaha, mis. PT Maju '
                        'Bersama atau Indomaret Pintu Tiga USU.',
                    helperMaxLines: 2,
                    prefixIcon: Icon(Icons.storefront_rounded),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (_receiptCounterparty case final suggested?)
                  _ReceiptHint(
                    key: const ValueKey('receipt-hint-counterparty'),
                    value: suggested,
                    onApply: busy
                        ? null
                        : () => setState(() {
                            _counterparty.text = suggested;
                            _aiCounterparty = suggested;
                          }),
                  ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  // Key ikut nilai agar akun yang dipilih dari struk tampil.
                  key: ValueKey('cash-$_cash'),
                  initialValue: _cashAccounts.any((a) => a.code == _cash)
                      ? _cash
                      : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Akun Kas/Bank',
                    helperText:
                        _payment != null &&
                            _cash != null &&
                            _cash == _receiptCashAccount?.code
                        ? 'Sesuai struk: dibayar ${_payment!.kind.label} '
                              '("${_payment!.evidence}").'
                        : null,
                  ),
                  items: [
                    for (final account in _cashAccounts)
                      DropdownMenuItem(
                        value: account.code,
                        child: Text('${account.code} · ${account.name}'),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _cash = value),
                ),
                if (_receiptCashHint case final suggested?)
                  _ReceiptHint(
                    key: const ValueKey('receipt-hint-cash'),
                    value:
                        '${_payment!.kind.label} → ${suggested.code} · '
                        '${suggested.name}',
                    onApply: busy
                        ? null
                        : () => setState(() => _cash = suggested.code),
                  ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  // Key ikut nilai agar pilihan dari chip/AI tampil di field.
                  key: ValueKey('category-${_type.name}-$_category'),
                  initialValue: _categories.any((a) => a.code == _category)
                      ? _category
                      : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _isReceivablePayment
                        ? 'Kategori (Piutang)'
                        : 'Kategori (${_type.categoryType.label})',
                    helperText: _category != null && _category == _aiCategory
                        ? 'Dipilih AI dari struk. Ubah bila kurang tepat.'
                        : null,
                  ),
                  items: [
                    for (final account in _categories)
                      DropdownMenuItem(
                        value: account.code,
                        child: Text('${account.code} · ${account.name}'),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _category = value),
                ),
                if (suggestions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _CategorySuggestions(
                    suggestions: suggestions,
                    selected: _category,
                    enabled: !busy,
                    onSelect: (code) => setState(() => _category = code),
                  ),
                ],
                if (_cashAccounts.isEmpty || _categories.isEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Akun belum tersedia. Minta Manager menyiapkan kategori akun default.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 16),
                // Hanya tampil bila perusahaan punya cost center aktif;
                // tanpa itu pilihannya cuma "Tanpa cost center".
                if (_costCenterOptions.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    key: const ValueKey('cost-center'),
                    initialValue:
                        _costCenterOptions.any((c) => c.id == _costCenter)
                        ? _costCenter
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Cost center (opsional)',
                      helperText:
                          'Untuk memisahkan biaya per divisi, proyek, atau '
                          'cabang. Boleh dikosongkan.',
                      helperMaxLines: 2,
                      prefixIcon: Icon(AppIcons.costCenter),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Tanpa cost center'),
                      ),
                      for (final center in _costCenterOptions)
                        DropdownMenuItem<String?>(
                          value: center.id,
                          child: Text(center.name),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() => _costCenter = value),
                  ),
                  const SizedBox(height: 16),
                ],
                _ReceiptSection(
                  receipt: _receipt,
                  hasSavedReceipt: _receipt == null && _hasSavedReceipt,
                  busy: busy || _picking || _reading,
                  reading: _reading,
                  aiNotice: _aiNotice,
                  onCamera: () => _pickReceipt(ImageSource.camera),
                  onGallery: () => _pickReceipt(ImageSource.gallery),
                  onClear: _clearReceipt,
                  onViewSaved: () => showReceiptDialog(
                    context,
                    () => widget.controller.loadReceipt(widget.existing!),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: busy || _reading ? null : _submit,
                  child: Text(
                    busy
                        ? 'Menyimpan…'
                        : widget.existing == null
                        ? 'Ajukan transaksi'
                        : 'Simpan perubahan',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Transaksi berstatus Menunggu dan belum memengaruhi saldo sampai disetujui Manager.',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Kartu berwarna untuk kolom nominal; warnanya mengikuti jenis transaksi.
class _AmountCard extends StatelessWidget {
  const _AmountCard({required this.type, required this.child});
  final TransactionType type;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final income = type == TransactionType.income;
    final color = income ? AppColors.mint : AppColors.pink;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.soft(color, .16),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          SquircleIconBadge(
            icon: income ? AppIcons.income : AppIcons.expense,
            bgColor: color,
            size: 44,
          ),
          const SizedBox(width: 12),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// Bagian foto bukti: ambil dari kamera/galeri, pratinjau, dan hapus.
class _ReceiptSection extends StatelessWidget {
  const _ReceiptSection({
    required this.receipt,
    required this.hasSavedReceipt,
    required this.busy,
    required this.onCamera,
    required this.onGallery,
    required this.onClear,
    required this.onViewSaved,
    this.reading = false,
    this.aiNotice,
  });
  final ReceiptImage? receipt;
  final bool hasSavedReceipt;
  final bool busy;
  final bool reading;
  final String? aiNotice;
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  final VoidCallback onClear;
  final VoidCallback onViewSaved;

  @override
  Widget build(BuildContext context) {
    final current = receipt;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              SquircleIconBadge(
                icon: AppIcons.receipt,
                bgColor: AppColors.purple,
                size: 36,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Foto bukti (opsional)',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Nota, struk, atau kuitansi. AI membaca struk dan mengisi form '
            'otomatis; Manager juga lebih cepat menyetujui.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (current != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.memory(
                current.bytes,
                height: 160,
                width: double.infinity,
                fit: BoxFit.cover,
                semanticLabel: 'Pratinjau foto bukti',
              ),
            ),
            const SizedBox(height: 8),
          ] else if (hasSavedReceipt) ...[
            TextButton.icon(
              onPressed: onViewSaved,
              icon: const Icon(Icons.image_rounded, size: 18),
              label: const Text('Lihat foto bukti tersimpan'),
            ),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : onCamera,
                icon: const Icon(Icons.photo_camera_rounded, size: 18),
                label: const Text('Kamera'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : onGallery,
                icon: const Icon(Icons.photo_library_rounded, size: 18),
                label: const Text('Galeri'),
              ),
              if (current != null || hasSavedReceipt)
                TextButton.icon(
                  onPressed: busy ? null : onClear,
                  icon: const Icon(Icons.delete_rounded, size: 18),
                  label: const Text('Hapus foto'),
                ),
            ],
          ),
          if (reading) ...[
            const SizedBox(height: 12),
            const Row(
              children: [
                SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Text('AI sedang membaca struk…'),
              ],
            ),
          ] else if (aiNotice != null) ...[
            const SizedBox(height: 12),
            _AiBanner(message: aiNotice!),
          ],
        ],
      ),
    );
  }
}

/// Penanda hasil AI agar pengguna tahu field mana yang perlu diperiksa.
class _AiBanner extends StatelessWidget {
  const _AiBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppColors.soft(AppColors.purple, .12),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.auto_awesome_rounded,
          size: 18,
          color: AppColors.purple,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(fontSize: 12, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

/// Chip saran kategori dari AI beserta tingkat keyakinan dan alasannya.
class _CategorySuggestions extends StatelessWidget {
  const _CategorySuggestions({
    required this.suggestions,
    required this.selected,
    required this.enabled,
    required this.onSelect,
  });
  final List<CategorySuggestion> suggestions;
  final String? selected;
  final bool enabled;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final top = suggestions.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.auto_awesome_rounded, size: 16, color: AppColors.purple),
            SizedBox(width: 6),
            Text(
              'Saran kategori AI',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final s in suggestions)
              ChoiceChip(
                key: ValueKey('ai-suggestion-${s.account.code}'),
                label: Text('${s.account.name} · ${s.percent}%'),
                selected: s.account.code == selected,
                onSelected: enabled ? (_) => onSelect(s.account.code) : null,
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          top.evidence.isEmpty
              ? 'Berdasarkan ${top.source.label}.'
              : 'Berdasarkan ${top.source.label}: '
                    '${top.evidence.map((w) => '"$w"').join(', ')}.',
          style: const TextStyle(color: AppColors.muted, fontSize: 11),
        ),
      ],
    );
  }
}

/// Saran dari struk yang berbeda dari isian pengguna. Tidak menimpa apa pun
/// sampai pengguna menekan "Pakai".
class _ReceiptHint extends StatelessWidget {
  const _ReceiptHint({
    super.key,
    required this.value,
    required this.onApply,
    this.prefix = 'Struk: ',
    this.actionLabel = 'Pakai',
    this.warning = false,
  });
  final String value;
  final VoidCallback? onApply;
  final String prefix;
  final String actionLabel;

  /// Ditonjolkan sebagai peringatan, mis. jenis transaksi tidak cocok.
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final color = warning ? const Color(0xFFD1236E) : AppColors.purple;
    final row = Row(
      children: [
        Icon(
          warning ? Icons.warning_amber_rounded : Icons.receipt_long_rounded,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '$prefix$value',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            maxLines: warning ? 2 : 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        TextButton(
          onPressed: onApply,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(actionLabel),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: warning
          ? Container(
              padding: const EdgeInsets.only(left: 10),
              decoration: BoxDecoration(
                color: AppColors.soft(color, .1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: row,
            )
          : row,
    );
  }
}
