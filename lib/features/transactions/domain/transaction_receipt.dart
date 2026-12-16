import 'dart:convert';
import 'dart:typed_data';

/// Foto bukti transaksi disimpan sebagai base64 di Firestore (dokumen
/// `transaction_receipts/{txId}`), bukan Firebase Storage, agar tidak butuh
/// paket berbayar. Batas sama dengan Rules: dokumen Firestore maks 1 MiB.
abstract final class ReceiptLimits {
  /// Panjang maksimum teks base64 (~650 KB data gambar).
  static const maxBase64Length = 900000;

  /// Ukuran sisi terpanjang saat memilih foto; menjaga ukuran tetap kecil.
  static const maxDimension = 1280.0;
  static const imageQuality = 60;
}

/// Foto bukti yang siap diunggah.
class ReceiptImage {
  const ReceiptImage({required this.base64Data, required this.contentType});

  final String base64Data;
  final String contentType;

  Uint8List get bytes => base64Decode(base64Data);

  /// Mengubah byte gambar menjadi [ReceiptImage]. Mengembalikan pesan galat
  /// bila format tidak didukung atau ukuran melebihi batas.
  static (ReceiptImage?, String?) fromBytes(Uint8List bytes) {
    final type = detectImageType(bytes);
    if (type == null) {
      return (null, 'Format foto tidak didukung. Gunakan JPG, PNG, atau WebP.');
    }
    final data = base64Encode(bytes);
    if (data.length > ReceiptLimits.maxBase64Length) {
      return (null, 'Foto terlalu besar. Pilih foto lain atau potong fotonya.');
    }
    return (ReceiptImage(base64Data: data, contentType: type), null);
  }
}

/// Mengenali JPG/PNG/WebP dari byte awal file (tidak percaya ekstensi).
String? detectImageType(Uint8List bytes) {
  bool starts(List<int> magic, [int offset = 0]) {
    if (bytes.length < offset + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[offset + i] != magic[i]) return false;
    }
    return true;
  }

  if (starts([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  if (starts([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (starts([0x52, 0x49, 0x46, 0x46]) && starts([0x57, 0x45, 0x42, 0x50], 8)) {
    return 'image/webp';
  }
  return null;
}
