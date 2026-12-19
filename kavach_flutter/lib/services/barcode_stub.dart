/// Web fallback: ML Kit barcode scanning needs Android/iOS.
/// Typed/paste UPI string fallback still works for demo.
typedef BarcodeScan = ({
  String raw,
  double? centerX,
  double? centerY,
  double? widthRatio,
});

Future<String> scanBarcodeFromImage(String path) async => '';

Future<BarcodeScan> scanBarcodeDetailed(String path) async =>
    (raw: '', centerX: null, centerY: null, widthRatio: null);
