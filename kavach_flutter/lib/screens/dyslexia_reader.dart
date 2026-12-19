import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../services/easy_text.dart';
import '../services/settings.dart';
import '../services/voice_service.dart';
import '../widgets/common.dart';

/// Dyslexia (Easy Read) reader: OCR/typed text reflowed into short
/// sentences, one line in focus at a time (others dimmed), large
/// letter/word spacing, word-by-word highlight while TTS reads,
/// and a plain-language simplify toggle.
class DyslexiaReaderPage extends StatefulWidget {
  final String initialText;
  const DyslexiaReaderPage({super.key, this.initialText = ''});

  @override
  State<DyslexiaReaderPage> createState() => _DyslexiaReaderPageState();
}

class _DyslexiaReaderPageState extends State<DyslexiaReaderPage> {
  static const _sample =
      'Take one tablet after food in the morning. '
      'Drink sufficient water. If fever continues for two days, '
      'visit the doctor immediately. Keep this medicine away '
      'from children.';

  late final TextEditingController _input = TextEditingController(
    text: widget.initialText,
  );
  List<String> _sentences = const [];
  int _focus = 0;
  int _word = -1;
  bool _simplify = false;
  bool _playing = false;
  double _fontSize = 26;
  Timer? _wordTimer;

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  @override
  void dispose() {
    _wordTimer?.cancel();
    voiceService.stop();
    _input.dispose();
    super.dispose();
  }

  void _rebuild() {
    var text = _input.text.trim().isEmpty ? _sample : _input.text;
    if (_simplify) text = simplifyText(text);
    _sentences = splitSentences(text);
    _focus = _focus.clamp(0, _sentences.isEmpty ? 0 : _sentences.length - 1);
    _word = -1;
  }

  Future<void> _play() async {
    if (_sentences.isEmpty) return;
    setState(() => _playing = true);
    for (var i = _focus; i < _sentences.length && _playing; i++) {
      if (!mounted) return;
      setState(() {
        _focus = i;
        _word = -1;
      });
      final words = sentenceWords(_sentences[i]);
      // Approximate word timing from voice speed; highlight is a
      // reading guide, TTS itself reads the whole sentence.
      final perWord = Duration(
        milliseconds: (420 / (settings.voiceSpeed + 0.35)).round(),
      );
      _wordTimer?.cancel();
      _wordTimer = Timer.periodic(perWord, (t) {
        if (!mounted || !_playing) {
          t.cancel();
          return;
        }
        setState(() => _word = (_word + 1).clamp(0, words.length - 1));
        if (_word >= words.length - 1) t.cancel();
      });
      await say(_sentences[i]);
      _wordTimer?.cancel();
    }
    if (mounted) {
      setState(() {
        _playing = false;
        _word = -1;
      });
    }
  }

  Future<void> _stop() async {
    _playing = false;
    _wordTimer?.cancel();
    await voiceService.stop();
    if (mounted) {
      setState(() => _word = -1);
    }
  }

  Widget _sentenceText(int index) {
    final focused = index == _focus;
    final words = sentenceWords(_sentences[index]);
    final base = TextStyle(
      fontSize: focused ? _fontSize : _fontSize * 0.82,
      height: settings.lineSpacing,
      letterSpacing: 0.7,
      wordSpacing: 3,
      fontWeight: focused ? FontWeight.w700 : FontWeight.w500,
      color: focused
          ? KavachColors.ink
          : KavachColors.muted.withValues(alpha: 0.45),
    );
    if (!focused || _word < 0) {
      return Text(_sentences[index], style: base);
    }
    return RichText(
      text: TextSpan(
        style: base,
        children: [
          for (var w = 0; w < words.length; w++)
            TextSpan(
              text: w == words.length - 1 ? words[w] : '${words[w]} ',
              style: w == _word
                  ? base.copyWith(
                      backgroundColor: KavachColors.mint,
                      color: KavachColors.navy,
                    )
                  : null,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Easy Reader',
      helpText:
          'Ek line ek baar mein padho. Play dabao, awaaz ke saath '
          'shabd highlight hoga. Simplify on karne se mushkil shabd '
          'asaan ho jayenge.',
      creamBackground: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _input,
              maxLines: 3,
              style: const TextStyle(fontSize: 18, height: 1.4),
              decoration: const InputDecoration(
                hintText: 'Scan kiya text yahan aayega, ya type karo',
              ),
              onChanged: (_) => setState(_rebuild),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('Simplify', style: TextStyle(fontSize: 17)),
                  selected: _simplify,
                  onSelected: (v) => setState(() {
                    _simplify = v;
                    _rebuild();
                  }),
                ),
                ActionChip(
                  avatar: const Icon(Icons.text_decrease, size: 19),
                  label: const Text('Chhota', style: TextStyle(fontSize: 17)),
                  onPressed: () =>
                      setState(() => _fontSize = (_fontSize - 2).clamp(20, 38)),
                ),
                ActionChip(
                  avatar: const Icon(Icons.text_increase, size: 19),
                  label: const Text('Bada', style: TextStyle(fontSize: 17)),
                  onPressed: () =>
                      setState(() => _fontSize = (_fontSize + 2).clamp(20, 38)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: KavachColors.mint, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < _sentences.length; i++) ...[
                    if (i > 0) const SizedBox(height: 14),
                    InkWell(
                      onTap: () => setState(() => _focus = i),
                      child: _sentenceText(i),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: BigButton(
                    icon: Icons.skip_previous,
                    label: 'Pehli Line',
                    onTap: _focus > 0 ? () => setState(() => _focus--) : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: BigButton(
                    icon: _playing ? Icons.stop : Icons.play_arrow,
                    label: _playing ? 'Ruko' : 'Padho',
                    sub: 'awaaz + highlight',
                    color: KavachColors.teal,
                    onTap: _playing ? _stop : _play,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: BigButton(
                    icon: Icons.skip_next,
                    label: 'Agli Line',
                    onTap: _focus < _sentences.length - 1
                        ? () => setState(() => _focus++)
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
