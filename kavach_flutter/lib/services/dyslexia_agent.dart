// Dyslexia-first helpers for the total-control agent.
//
// Easy Read everywhere: cream, large font, wide spacing, short
// lines, one step at a time, voice instead of keyboard, spelling
// help. Pure functions so simplify/chunking is testable offline.
import 'easy_text.dart';

const dyslexiaExamples = <String>[
  'Ye page asaan me padho',
  'Form bhar do, likhna mushkil hai',
  'Ek step batao, dheere bolo',
  'Website kholo wikipedia.org, asaan me samjhao',
];

/// Short easy lines: simplify hard words, split sentences, then
/// chunk each sentence to at most [maxWords] words per line.
List<String> easyLines(String text, {int maxWords = 7}) {
  final simple = simplifyText(reflowText(text));
  final lines = <String>[];
  for (final sentence in splitSentences(simple)) {
    final words = sentenceWords(sentence);
    if (words.isEmpty) continue;
    for (var i = 0; i < words.length; i += maxWords) {
      final end = (i + maxWords).clamp(0, words.length);
      lines.add(words.sublist(i, end).join(' '));
    }
  }
  return lines;
}

/// One instruction at a time: chunk long step labels into short
/// spoken/display chunks, keeping order.
List<String> chunkStep(String label, {int maxWords = 8}) =>
    easyLines(label, maxWords: maxWords);

/// All plan steps chunked, for one-step-at-a-time display.
List<List<String>> chunkSteps(List<String> labels) => [
  for (final label in labels) chunkStep(label),
];

const _spellingFixes = <String, String>{
  'watsapp': 'WhatsApp',
  'whatsap': 'WhatsApp',
  'youtub': 'YouTube',
  'gogle': 'Google',
  'serch': 'search',
  'seach': 'search',
  'mesage': 'message',
  'massage': 'message',
  'addres': 'address',
  'adress': 'address',
  'hospitel': 'hospital',
  'medicin': 'medicine',
  'dawiai': 'dawai',
  'websit': 'website',
  'webiste': 'website',
  'pasword': 'password',
  'passwrod': 'password',
  'emial': 'email',
  'phne': 'phone',
  'numbr': 'number',
  'skool': 'school',
  'collage': 'college',
};

/// Gentle spelling help for typed commands/search. Returns the
/// corrected text; unknown words stay exactly as typed.
String correctSpelling(String text) {
  return text.replaceAllMapped(RegExp(r'[A-Za-z]+'), (m) {
    final word = m.group(0)!;
    return _spellingFixes[word.toLowerCase()] ?? word;
  });
}

/// True when the user asks for easy/slow/one-step help.
bool wantsEasyHelp(String raw) {
  final t = raw.toLowerCase();
  return [
    'asaan',
    'easy',
    'dheere',
    'slow',
    'ek step',
    'one step',
    'likhna mushkil',
    'padhna mushkil',
    'samjhao',
    'ruler',
  ].any(t.contains);
}

/// Voice-typing intent: user wants to speak instead of keyboard.
bool wantsVoiceTyping(String raw) {
  final t = raw.toLowerCase();
  return [
    'likhna mushkil',
    'type nahi',
    'bolkar likho',
    'voice typing',
    'form bhar do',
    'form bharo',
  ].any(t.contains);
}
