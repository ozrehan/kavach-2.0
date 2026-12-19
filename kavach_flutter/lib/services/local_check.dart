import 'package:kavach_client/kavach_client.dart';

/// Offline scam check used when the Serverpod server is unreachable
/// (e.g. phone cannot reach laptop localhost). Same verdict words as
/// the server so Result page + voice work with no network at all.
RakshaResult localCheck(String text, String language) {
  final low = text.toLowerCase();
  var score = 0;
  final reasons = <String>[];
  void hit(List<String> words, int pts, String reason) {
    if (words.any(low.contains)) {
      score += pts;
      reasons.add(reason);
    }
  }

  final advice =
      low.contains('mat do') ||
      low.contains('mat batao') ||
      low.contains('never share') ||
      low.contains('do not share');
  hit(['otp', 'pin', 'password', 'cvv'], 40, 'asks for OTP/PIN/password');
  hit(
    ['account band', 'account block', 'kyc', 'bank band'],
    30,
    'bank/KYC threat',
  );
  hit(
    ['turant', 'abhi', 'urgent', 'last chance', 'warna'],
    15,
    'urgency pressure',
  );
  hit(
    ['prize', 'lottery', 'jeet', 'free money', 'refund'],
    25,
    'prize/refund bait',
  );
  hit(
    ['upi', 'payment karo', 'paisa bhejo', 'transfer'],
    20,
    'money transfer ask',
  );
  hit(['bit.ly', 'tinyurl', 'http://', 'https://'], 15, 'suspicious link');
  hit(['kisi ko mat', 'secret', 'gupt'], 15, 'secrecy pressure');
  if (advice) score = 0;
  final verdict = score >= 55 ? 'FRAUD' : (score >= 25 ? 'RISKY' : 'SAFE');
  final conf = verdict == 'SAFE' ? 70 : (50 + score ~/ 2).clamp(55, 97);
  final spoken = switch (verdict) {
    'FRAUD' =>
      'Ruko! Ye fraud lagta hai. OTP, PIN ya paisa bilkul mat do. '
          'Wajah: ${reasons.join(', ')}.',
    'RISKY' =>
      'Dhyaan do, ye risky hai. Pehle family se poochho. '
          'Wajah: ${reasons.join(', ')}.',
    _ => 'Ye message safe lagta hai. Phir bhi OTP ya PIN kabhi mat do.',
  };
  final lines = text
      .split(RegExp(r'[.!?\n]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .take(6)
      .join('\n');
  return RakshaResult(
    verdict: verdict,
    spokenText: spoken,
    easyLines: lines.isEmpty ? text : lines,
    reasons: reasons.isEmpty
        ? 'no scam signal found (offline check)'
        : reasons.join(', '),
    confidence: conf,
    detectedLanguage: language,
  );
}
