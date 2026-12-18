import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/widgets/list_section.dart';
import '../../../core/widgets/motion.dart';
import '../../auth/presentation/widgets/auth_layout.dart';
import '../../transactions/domain/transaction_receipt.dart';
import '../application/company_controller.dart';
import '../domain/company.dart';
import 'company_form_page.dart';

/// Profil perusahaan: foto logo, identitas usaha, kontak, dan tim.
/// Semua anggota dapat melihat; hanya Manager yang dapat mengubah.
class CompanyProfilePage extends StatefulWidget {
  const CompanyProfilePage({
    super.key,
    required this.company,
    required this.controller,
    this.picker,
  });
  final CompanyContext company;
  final CompanyController controller;

  /// Dapat diganti saat pengujian.
  final ImagePicker? picker;

  @override
  State<CompanyProfilePage> createState() => _CompanyProfilePageState();
}

// State profil perusahaan; _picking menandai sedang memilih/mengunggah foto.
class _CompanyProfilePageState extends State<CompanyProfilePage> {
  late final _picker = widget.picker ?? ImagePicker();
  bool _picking = false;

  // Tombol ubah hanya ditampilkan untuk Manager.
  bool get _isManager => widget.company.role == CompanyRole.manager;

  // Ambil foto dari kamera/galeri, perkecil, lalu simpan sebagai logo.
  Future<void> _pickPhoto(ImageSource source) async {
    setState(() => _picking = true);
    try {
      // Logo cukup kecil: diperkecil dan dikompres sebelum disimpan.
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (detectImageType(bytes) == null) {
        _snack('Format foto tidak didukung. Gunakan JPG, PNG, atau WebP.');
        return;
      }
      final ok = await widget.controller.updateLogoImage(base64Encode(bytes));
      if (ok) _snack('Foto perusahaan diperbarui.');
    } on PlatformException {
      _snack('Kamera/galeri tidak dapat dibuka. Periksa izin aplikasi.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  // Helper menampilkan SnackBar berisi pesan singkat.
  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // Bottom sheet pilihan: kamera, galeri, atau hapus foto.
  Future<void> _photoOptions() async {
    final company = widget.company.company;
    final hasLogo = company.logoImage != null || company.logoSvg != null;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: ListGroup(
            children: [
              NavRow(
                key: const ValueKey('photo-camera'),
                icon: Icons.photo_camera_rounded,
                title: 'Ambil dari kamera',
                onTap: () => Navigator.pop(context, 'camera'),
              ),
              NavRow(
                key: const ValueKey('photo-gallery'),
                icon: Icons.photo_library_rounded,
                color: AppColors.mint,
                title: 'Pilih dari galeri',
                onTap: () => Navigator.pop(context, 'gallery'),
              ),
              if (hasLogo)
                NavRow(
                  key: const ValueKey('photo-remove'),
                  icon: Icons.delete_rounded,
                  color: AppColors.pink,
                  title: 'Hapus foto',
                  titleColor: AppColors.pink,
                  onTap: () => Navigator.pop(context, 'remove'),
                ),
            ],
          ),
        ),
      ),
    );
    switch (choice) {
      case 'camera':
        await _pickPhoto(ImageSource.camera);
      case 'gallery':
        await _pickPhoto(ImageSource.gallery);
      case 'remove':
        final controller = widget.controller;
        final ok =
            await controller.updateLogoImage(null) &&
            (company.logoSvg == null || await controller.updateLogo(null));
        if (ok) _snack('Foto perusahaan dihapus.');
    }
  }

  // Buka bottom sheet untuk mengedit profil perusahaan.
  Future<void> _editProfile() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _EditProfileSheet(
        company: widget.company.company,
        controller: widget.controller,
      ),
    );
    if (saved == true) _snack('Profil perusahaan disimpan.');
  }

  // Tampilan profil: header logo, info usaha, kontak, dan menu tim.
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Profil perusahaan')),
    body: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final company =
            widget.controller.context?.company ?? widget.company.company;
        final busy = widget.controller.busy || _picking;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            FadeSlideIn(
              child: _ProfileHeader(
                company: company,
                role: widget.company.role,
                busy: busy,
                onChangePhoto: _isManager ? _photoOptions : null,
              ),
            ),
            if (widget.controller.message != null) ...[
              const SizedBox(height: 12),
              AuthMessage(message: widget.controller.message!),
            ],
            const SizedBox(height: 24),
            const SectionLabel('Informasi usaha'),
            ListGroup(
              children: [
                InfoRow(
                  icon: Icons.apartment_rounded,
                  label: 'Nama perusahaan',
                  value: company.name,
                ),
                InfoRow(
                  icon: Icons.category_rounded,
                  label: 'Jenis usaha',
                  value: company.businessType,
                ),
                const InfoRow(
                  icon: Icons.payments_rounded,
                  label: 'Mata uang',
                  value: 'Rupiah (IDR)',
                ),
                InfoRow(
                  icon: Icons.event_rounded,
                  label: 'Awal pembukuan',
                  value: formatShortDate(company.bookkeepingStartDate),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const SectionLabel('Kontak'),
            ListGroup(
              children: [
                InfoRow(
                  icon: Icons.place_rounded,
                  label: 'Alamat',
                  value: company.address,
                ),
                InfoRow(
                  icon: Icons.call_rounded,
                  label: 'Telepon',
                  value: company.phoneNumber,
                ),
                InfoRow(
                  icon: Icons.mail_rounded,
                  label: 'Email',
                  value: company.email,
                ),
              ],
            ),
            if (_isManager) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const ValueKey('edit-company-profile'),
                onPressed: busy ? null : _editProfile,
                icon: const Icon(Icons.edit_rounded),
                label: const Text('Edit profil perusahaan'),
              ),
              const SizedBox(height: 20),
              const SectionLabel('Tim'),
              NavCard(
                icon: Icons.group_add_rounded,
                color: AppColors.mint,
                title: 'Undang tim Finance',
                subtitle: 'Kirim undangan lewat email dan kelola anggota.',
                onTap: () => context.push('/company/invitations'),
              ),
            ] else ...[
              const SizedBox(height: 16),
              const Text(
                'Hanya Manager yang dapat mengubah profil perusahaan.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ],
        );
      },
    ),
  );
}

// Header profil: logo perusahaan, nama, dan tombol ganti foto.
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.company,
    required this.role,
    required this.busy,
    required this.onChangePhoto,
  });
  final Company company;
  final CompanyRole role;
  final bool busy;
  final VoidCallback? onChangePhoto;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(listCardRadius),
      border: Border.all(color: AppColors.border),
      boxShadow: softShadow(),
    ),
    child: Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border, width: 2),
              ),
              child: CompanyLogo.of(company, size: 96),
            ),
            if (onChangePhoto != null)
              Positioned(
                right: -8,
                bottom: -8,
                child: Material(
                  color: AppColors.primary,
                  shape: const CircleBorder(
                    side: BorderSide(color: Colors.white, width: 3),
                  ),
                  child: InkWell(
                    key: const ValueKey('change-company-photo'),
                    customBorder: const CircleBorder(),
                    onTap: busy ? null : onChangePhoto,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.photo_camera_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          company.name,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.3),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            _Tag(text: company.businessType, color: AppColors.primary),
            _Tag(text: 'Anda: ${role.label}', color: AppColors.mint),
          ],
        ),
        if (onChangePhoto != null) ...[
          const SizedBox(height: 12),
          TextButton(
            onPressed: busy ? null : onChangePhoto,
            child: const Text('Ganti foto perusahaan'),
          ),
        ],
      ],
    ),
  );
}

// Label kecil (tag), mis. jenis usaha.
class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Color.lerp(Colors.white, color, .14),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: Color.lerp(color, Colors.black, .25),
      ),
    ),
  );
}

// Bottom sheet form edit profil perusahaan.
class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.company, required this.controller});
  final Company company;
  final CompanyController controller;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final _name = TextEditingController(text: widget.company.name);
  late final _address = TextEditingController(text: widget.company.address);
  late final _phone = TextEditingController(text: widget.company.phoneNumber);
  late final _email = TextEditingController(text: widget.company.email);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _address, _phone, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  // Validasi lalu simpan perubahan profil; tutup sheet jika berhasil.
  Future<void> _save() async {
    final update = CompanyProfileUpdate(
      name: _name.text,
      address: _address.text,
      phoneNumber: _phone.text,
      email: _email.text,
    );
    final error = update.validate();
    setState(() => _error = error);
    if (error != null) return;
    setState(() => _saving = true);
    final ok = await widget.controller.updateProfile(update);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _error = widget.controller.message);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(
      left: 20,
      right: 20,
      bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
    ),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Edit profil perusahaan',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          if (_error != null) AuthMessage(message: _error!),
          TextField(
            controller: _name,
            maxLength: 100,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nama perusahaan',
              prefixIcon: Icon(Icons.apartment_rounded),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _address,
            maxLength: 500,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Alamat (opsional)',
              prefixIcon: Icon(Icons.place_rounded),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Telepon (opsional)',
              prefixIcon: Icon(Icons.call_rounded),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email (opsional)',
              prefixIcon: Icon(Icons.mail_rounded),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}
