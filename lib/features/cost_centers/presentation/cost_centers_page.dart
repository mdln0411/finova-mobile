import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/widgets/finova_card.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/squircle_icon_badge.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../company/domain/company.dart';
import '../domain/cost_center.dart';

/// Daftar cost center perusahaan. Manager dapat menambah dan
/// menonaktifkan; Finance hanya melihat dan memakainya di transaksi.
class CostCentersPage extends StatefulWidget {
  const CostCentersPage({
    super.key,
    required this.company,
    required this.repository,
  });
  final CompanyContext company;
  final CostCentersRepository repository;

  @override
  State<CostCentersPage> createState() => _CostCentersPageState();
}

// State halaman cost center; data didengarkan secara realtime lewat Stream.
class _CostCentersPageState extends State<CostCentersPage> {
  late Stream<List<CostCenter>> _stream = _watch();
  bool _busy = false;
  String? _error;
  String? _notice;

  String get _companyId => widget.company.company.id;
  bool get _isManager => widget.company.role == CompanyRole.manager;

  // Stream daftar cost center dari repository (Firestore).
  Stream<List<CostCenter>> _watch() =>
      widget.repository.watchCostCenters(_companyId);

  // Helper menjalankan aksi (tambah/nonaktifkan) dengan status loading dan pesan sukses/gagal.
  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await action();
      if (mounted) setState(() => _notice = success);
    } on CostCenterFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Buka dialog tambah cost center lalu simpan jika nama diisi.
  Future<void> _add() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _AddCostCenterDialog(),
    );
    if (name == null) return;
    await _run(
      () => widget.repository.create(_companyId, name),
      'Cost center "${name.trim()}" ditambahkan.',
    );
  }

  // StreamBuilder membangun ulang daftar setiap data di database berubah.
  @override
  Widget build(BuildContext context) => StreamBuilder<List<CostCenter>>(
    stream: _stream,
    builder: (context, snapshot) {
      final items = snapshot.data ?? const <CostCenter>[];
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const PageHeader(
            title: 'Cost Center',
            subtitle: 'Kelompokkan transaksi per divisi, proyek, atau cabang agar biaya mudah dipantau.',
            icon: AppIcons.costCenter,
            color: AppColors.sky,
          ),
          const SizedBox(height: 20),
          if (_isManager) ...[
            FilledButton.icon(
              onPressed: _busy ? null : _add,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tambah cost center'),
            ),
            const SizedBox(height: 16),
          ],
          if (_error != null) AuthMessage(message: _error!),
          if (_notice != null) AuthMessage(message: _notice!, isError: false),
          if (snapshot.hasError) ...[
            AuthMessage(
              message: snapshot.error is CostCenterFailure
                  ? (snapshot.error! as CostCenterFailure).message
                  : 'Cost center belum dapat dimuat.',
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() => _stream = _watch()),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ] else if (!snapshot.hasData)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (items.isEmpty)
            EmptyState(
              message: 'Belum ada cost center.',
              hint: _isManager
                  ? 'Contoh: Operasional, Pemasaran, Cabang Bandung.'
                  : 'Minta Manager menambahkan cost center.',
            )
          else
            for (final (i, item) in items.indexed) ...[
              FadeSlideIn(
                key: ValueKey(item.id),
                delay: staggerDelay(i),
                child: FinovaCard(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      SquircleIconBadge(
                        icon: AppIcons.costCenter,
                        bgColor: item.isActive
                            ? AppColors.sky
                            : AppColors.muted,
                        size: 44,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.isActive ? 'Aktif' : 'Nonaktif',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_isManager)
                        Switch(
                          value: item.isActive,
                          onChanged: _busy
                              ? null
                              : (value) => _run(
                                  () => widget.repository.setActive(
                                    _companyId,
                                    item.id,
                                    value,
                                  ),
                                  value
                                      ? '${item.name} diaktifkan.'
                                      : '${item.name} dinonaktifkan.',
                                ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
        ],
      );
    },
  );
}

// Dialog isian nama cost center baru.
class _AddCostCenterDialog extends StatefulWidget {
  const _AddCostCenterDialog();

  @override
  State<_AddCostCenterDialog> createState() => _AddCostCenterDialogState();
}

class _AddCostCenterDialogState extends State<_AddCostCenterDialog> {
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  // Validasi nama tidak kosong lalu kembalikan ke halaman.
  void _submit() {
    final error = validateCostCenterName(_name.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tambah cost center'),
    content: TextField(
      controller: _name,
      autofocus: true,
      maxLength: CostCenterLimits.maxName,
      decoration: InputDecoration(
        labelText: 'Nama',
        hintText: 'mis. Pemasaran',
        errorText: _error,
      ),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Simpan')),
    ],
  );
}
