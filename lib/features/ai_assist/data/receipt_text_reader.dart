import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Membaca teks dari foto struk. Dibuat sebagai antarmuka agar form bisa
/// dites dengan pembaca palsu tanpa kamera/ML Kit.
abstract class ReceiptTextReader {
  /// False bila platform tidak mendukung OCR (mis. web/desktop).
  bool get isSupported;

  /// Mengembalikan teks per baris dari gambar di [imagePath].
  Future<String> read(String imagePath);
}

/// OCR di perangkat memakai Google ML Kit (skrip Latin). Tidak butuh
/// internet dan foto tidak dikirim ke server mana pun.
class MlKitReceiptTextReader implements ReceiptTextReader {
  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<String> read(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(imagePath),
      );
      return _linesInReadingOrder(result);
    } finally {
      await recognizer.close();
    }
  }

  /// ML Kit mengelompokkan teks per blok kolom, sehingga label "TOTAL" dan
  /// nilainya di kanan bisa terpisah jauh. Baris yang sejajar vertikal
  /// digabung kembali agar parser melihat "TOTAL 45.000" dalam satu baris.
  String _linesInReadingOrder(RecognizedText result) {
    final lines = [
      for (final block in result.blocks)
        for (final line in block.lines) line,
    ]..sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));

    final rows = <List<TextLine>>[];
    for (final line in lines) {
      final box = line.boundingBox;
      final row = rows.isEmpty ? null : rows.last;
      if (row != null) {
        final ref = row.first.boundingBox;
        final overlap =
            (box.bottom < ref.bottom ? box.bottom : ref.bottom) -
            (box.top > ref.top ? box.top : ref.top);
        if (overlap > box.height * 0.5) {
          row.add(line);
          continue;
        }
      }
      rows.add([line]);
    }
    return rows
        .map(
          (row) =>
              (row..sort(
                    (a, b) => a.boundingBox.left.compareTo(b.boundingBox.left),
                  ))
                  .map((line) => line.text)
                  .join(' '),
        )
        .join('\n');
  }
}
