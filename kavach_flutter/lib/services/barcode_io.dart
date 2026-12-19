import 'dart:io';
import 'dart:ui' as ui;

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';

/// Result with framing data: box centre + width as 0..1 ratios,
/// used for guided-camera prompts ("move left", "come closer").
typedef BarcodeScan = ({
  String raw,
  double? centerX,
  double? centerY,
  double? widthRatio,
});

/// On-device QR/barcode scan from a photo (Android/iOS).
Future<String> scanBarcodeFromImage(String path) async =>
    (await scanBarcodeDetailed(path)).raw;

Future<BarcodeScan> scanBarcodeDetailed(String path) async {
  final scanner = BarcodeScanner(formats: [BarcodeFormat.qrCode]);
  try {
    final barcodes = await scanner.processImage(
      InputImage.fromFilePath(path),
    );
    for (final b in barcodes) {
      final v = b.rawValue;
      if (v == null || v.isEmpty) continue;
      final box = b.boundingBox;
      double? cx, cy, wr;
      try {
        final bytes = await File(path).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        final w = frame.image.width.toDouble();
        final h = frame.image.height.toDouble();
        frame.image.dispose();
        if (w > 0 && h > 0) {
          cx = box.center.dx / w;
          cy = box.center.dy / h;
          wr = box.width / w;
        }
      } catch (_) {
        // Framing ratios are optional; raw value still returned.
      }
      return (raw: v, centerX: cx, centerY: cy, widthRatio: wr);
    }
    return (raw: '', centerX: null, centerY: null, widthRatio: null);
  } finally {
    await scanner.close();
  }
}
