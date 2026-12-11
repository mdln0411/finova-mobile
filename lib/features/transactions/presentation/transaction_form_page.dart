import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/motion.dart';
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
  });
  final TransactionsController controller;
  final List<ChartAccount> accounts;
  final DateTime bookkeepingStartDate;
  final List<CostCenter> costCenters;
  final FinanceTransaction? existing;

  @override
  State<TransactionFormPage> createState() => _TransactionFormPageState();
}

class _TransactionFormPageState extends State<TransactionFormPage> {
  late final _id = widget.existing?.id ?? widget.controller.newTransactionId();
  late TransactionType _type = widget.existing?.type ?? TransactionType.expense;
  late final _amount = TextEditingController(
    text: widget.existing == null ? '' : widget.existing!.amount.toString(),
  );
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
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

  bool get _hasSavedReceipt =>
      (widget.existing?.hasReceipt ?? false) && !_removeReceipt;

  /// Cost center aktif, ditambah yang sudah terpilih walau kini nonaktif.
  List<CostCenter> get _costCenterOptions => widget.costCenters
      .where((c) => c.isActive || c.id == widget.existing?.costCenterId)
      .toList();

  bool get _isReceivablePayment => widget.existing?.receivableId != null;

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

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final first = dateOnly(widget.bookkeepingStartDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(first) ? first : _date,
      firstDate: first.isAfter(today) ? today : first,
      lastDate: today,
    );
    if (picked != null) setState(() => _date = dateOnly(picked));
  }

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

  void _clearReceipt() => setState(() {
    _receipt = null;
    if (widget.existing?.hasReceipt ?? false) _removeReceipt = true;
  });

  Future<void> _submit() async {
    final draft = TransactionDraft(
      type: _type,
      amount: int.tryParse(_amount.text) ?? 0,
      date: _date,
      description: _description.text,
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

  @override
  Widget build(BuildContext context) {
    final amount = int.tryParse(_amount.text);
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
                      : (value) => setState(() {
                          _type = value.first;
                          _category = null;
                        }),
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
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: busy ? null : _pickDate,
                  icon: const Icon(Icons.event_rounded),
                  label: Text('Tanggal: ${formatShortDate(_date)}'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _description,
                  enabled: !busy,
                  maxLength: TransactionLimits.maxDescription,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan',
                    prefixIcon: Icon(Icons.notes_rounded),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: const ValueKey('cash'),
                  initialValue: _cashAccounts.any((a) => a.code == _cash)
                      ? _cash
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Akun Kas/Bank'),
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
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('category-${_type.name}'),
                  initialValue: _categories.any((a) => a.code == _category)
                      ? _category
                      : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _isReceivablePayment
                        ? 'Kategori (Piutang)'
                        : 'Kategori (${_type.categoryType.label})',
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
                if (_cashAccounts.isEmpty || _categories.isEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Akun belum tersedia. Minta Manager menyiapkan kategori akun default.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  key: const ValueKey('cost-center'),
                  initialValue:
                      _costCenterOptions.any((c) => c.id == _costCenter)
                      ? _costCenter
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Cost center (opsional)',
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
                _ReceiptSection(
                  receipt: _receipt,
                  hasSavedReceipt: _receipt == null && _hasSavedReceipt,
                  busy: busy || _picking,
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
                  onPressed: busy ? null : _submit,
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
  });
  final ReceiptImage? receipt;
  final bool hasSavedReceipt;
  final bool busy;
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
            'Nota, struk, atau kuitansi. Membantu Manager menyetujui lebih cepat.',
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
        ],
      ),
    );
  }
}
