import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/constants/app_icons.dart';
import '../../../../core/widgets/squircle_icon_badge.dart';
import '../../domain/transaction_receipt.dart';

/// Memilih foto nota dari kamera/galeri dengan batas ukuran yang sama
/// seperti foto bukti transaksi. Null bila pengguna membatalkan; selain itu
/// berisi foto atau pesan galat.
Future<(ReceiptImage?, String?)?> pickReceiptImage(ImageSource source) async {
  try {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: ReceiptLimits.maxDimension,
      maxHeight: ReceiptLimits.maxDimension,
      imageQuality: ReceiptLimits.imageQuality,
    );
    if (file == null) return null;
    return ReceiptImage.fromBytes(await file.readAsBytes());
  } on PlatformException {
    return (null, 'Kamera/galeri tidak dapat dibuka. Periksa izin aplikasi.');
  }
}

/// Kartu lampiran foto nota tanpa pembacaan OCR: ambil dari kamera/galeri,
/// pratinjau, lihat foto tersimpan, dan hapus.
class ReceiptAttachmentCard extends StatelessWidget {
  const ReceiptAttachmentCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.receipt,
    required this.hasSavedReceipt,
    required this.busy,
    required this.onPick,
    required this.onClear,
    required this.onViewSaved,
  });

  final String title;
  final String subtitle;

  /// Foto baru yang belum disimpan.
  final ReceiptImage? receipt;

  /// Ada foto tersimpan dan belum diganti/dihapus.
  final bool hasSavedReceipt;
  final bool busy;
  final ValueChanged<ImageSource> onPick;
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
          Row(
            children: [
              const SquircleIconBadge(
                icon: AppIcons.receipt,
                bgColor: AppColors.purple,
                size: 36,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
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
                semanticLabel: 'Pratinjau foto nota',
              ),
            ),
            const SizedBox(height: 8),
          ] else if (hasSavedReceipt) ...[
            TextButton.icon(
              onPressed: onViewSaved,
              icon: const Icon(Icons.image_rounded, size: 18),
              label: const Text('Lihat foto nota tersimpan'),
            ),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => onPick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_rounded, size: 18),
                label: const Text('Kamera'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => onPick(ImageSource.gallery),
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
