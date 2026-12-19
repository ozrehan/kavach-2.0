// Guided camera framing heuristics.
//
// Honest scope: Kavach 2.0 captures a photo (image_picker), it does not
// run a live camera stream. Guidance therefore works in two places:
// 1. Before capture: spoken step-by-step positioning prompts.
// 2. After capture: ML Kit bounding-box / OCR-quality feedback so
//    the next photo is better ("move left", "come closer", ...).

enum FrameHint {
  good,
  moveLeft,
  moveRight,
  moveUp,
  moveDown,
  closer,
  farther,
  retake,
}

/// [centerX]/[centerY]: detected box centre as 0..1 of image size.
/// [boxWidthRatio]: box width as 0..1 of image width.
FrameHint hintForBox({
  required double centerX,
  required double centerY,
  required double boxWidthRatio,
}) {
  if (boxWidthRatio < 0.25) return FrameHint.closer;
  if (boxWidthRatio > 0.95) return FrameHint.farther;
  if (centerX < 0.38) return FrameHint.moveRight;
  if (centerX > 0.62) return FrameHint.moveLeft;
  if (centerY < 0.35) return FrameHint.moveDown;
  if (centerY > 0.65) return FrameHint.moveUp;
  return FrameHint.good;
}

/// OCR quality gate: too few readable characters usually means the
/// photo was far, dark or blurred.
FrameHint hintForOcrText(String text) {
  final letters = text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length;
  if (letters == 0) return FrameHint.retake;
  if (letters < 12) return FrameHint.closer;
  return FrameHint.good;
}

String frameHintSpoken(FrameHint hint, String language) {
  final te = language.startsWith('te');
  final en = language.startsWith('en');
  return switch (hint) {
    FrameHint.good =>
      en
          ? 'Good. Hold steady.'
          : te
          ? 'Bagundi. Steady ga pattukondi.'
          : 'Theek hai. Phone steady rakho.',
    FrameHint.moveLeft =>
      en
          ? 'Move phone a little left.'
          : te
          ? 'Phone konchem edama vaipu jarapandi.'
          : 'Phone thoda left karo.',
    FrameHint.moveRight =>
      en
          ? 'Move phone a little right.'
          : te
          ? 'Phone konchem kudi vaipu jarapandi.'
          : 'Phone thoda right karo.',
    FrameHint.moveUp =>
      en
          ? 'Move phone a little up.'
          : te
          ? 'Phone konchem paiki jarapandi.'
          : 'Phone thoda upar karo.',
    FrameHint.moveDown =>
      en
          ? 'Move phone a little down.'
          : te
          ? 'Phone konchem kindiki jarapandi.'
          : 'Phone thoda neeche karo.',
    FrameHint.closer =>
      en
          ? 'Come closer. Fill the frame with the paper.'
          : te
          ? 'Daggaraga randi. Paper frame motham kanipinchali.'
          : 'Paas aao. Paper poore frame mein aana chahiye.',
    FrameHint.farther =>
      en
          ? 'Move a little back.'
          : te
          ? 'Konchem venakki jaragandi.'
          : 'Thoda peeche karo.',
    FrameHint.retake =>
      en
          ? 'Nothing readable. More light, hold steady, try again.'
          : te
          ? 'Emi chadava ledu. Velugu ekkuva petti, steady ga malli try cheyandi.'
          : 'Kuch padha nahi gaya. Roshni zyada karo, steady rakho, phir try karo.',
  };
}

/// Spoken steps before the camera opens, per scan mode.
String framingStepsSpoken(String mode, String language) {
  final te = language.startsWith('te');
  final en = language.startsWith('en');
  final what = switch (mode) {
    'qr' =>
      en
          ? 'QR code'
          : te
          ? 'QR code'
          : 'QR code',
    'currency' =>
      en
          ? 'note'
          : te
          ? 'note'
          : 'note',
    'signboard' =>
      en
          ? 'board'
          : te
          ? 'board'
          : 'board',
    _ =>
      en
          ? 'paper'
          : te
          ? 'paper'
          : 'paper',
  };
  return en
      ? 'Keep the $what flat. Phone straight above it, one hand distance. '
            'Fill the frame, hold steady, then tap capture.'
      : te
      ? '$what samam ga pettandi. Phone neruga paina, oka cheyyi dooram. '
            'Frame motham kanipinchali, steady ga pattukuni capture kottandi.'
      : '$what seedha rakho. Phone upar seedha, ek haath ki doori. '
            'Poora frame bharo, steady rakho, phir capture dabao.';
}
