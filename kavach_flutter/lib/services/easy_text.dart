// Pure text helpers for the Dyslexia (Easy Read) reader.
// No ML: reflow + sentence splitting + a small plain-language map,
// so behaviour is predictable and testable offline.

/// Join hard-wrapped OCR lines into paragraphs. Blank lines stay
/// paragraph breaks; single line breaks become spaces.
String reflowText(String raw) {
  final paragraphs = raw.split(RegExp(r'\n\s*\n'));
  final cleaned = paragraphs
      .map(
        (p) => p
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .join(' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim(),
      )
      .where((p) => p.isNotEmpty)
      .toList();
  return cleaned.join('\n\n');
}

/// Split into short sentences for line-focus reading. Keeps the
/// ending punctuation with each sentence.
List<String> splitSentences(String text) {
  final flat = reflowText(text).replaceAll('\n\n', ' ');
  if (flat.isEmpty) return const [];
  final parts = flat
      .split(RegExp(r'(?<=[.!?।])\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  // Very long sentences are hard to track: break at commas too.
  final out = <String>[];
  for (final s in parts) {
    if (s.split(' ').length <= 14) {
      out.add(s);
    } else {
      out.addAll(
        s
            .split(RegExp(r',\s+'))
            .map((c) => c.trim())
            .where((c) => c.isNotEmpty),
      );
    }
  }
  return out;
}

const _plainWords = <String, String>{
  'approximately': 'about',
  'assistance': 'help',
  'commence': 'start',
  'consequently': 'so',
  'demonstrate': 'show',
  'difficult': 'hard',
  'immediately': 'now',
  'important': 'needed',
  'information': 'details',
  'medicine': 'dawai',
  'notification': 'message',
  'obtain': 'get',
  'purchase': 'buy',
  'receive': 'get',
  'required': 'needed',
  'sufficient': 'enough',
  'therefore': 'so',
  'utilize': 'use',
  'verify': 'check',
};

/// Light simplify: common hard words -> plain words. Numbers, names
/// and medicine names are never changed.
String simplifyText(String text) {
  var out = text;
  _plainWords.forEach((hard, plain) {
    out = out.replaceAll(
      RegExp('\\b$hard\\b', caseSensitive: false),
      plain,
    );
  });
  return out;
}

/// Words of one sentence, for word-by-word highlight.
List<String> sentenceWords(String sentence) =>
    sentence.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
