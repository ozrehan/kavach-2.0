import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../services/dyslexia_agent.dart';
import '../services/settings.dart';
import '../services/voice_service.dart';
import 'common.dart';

/// Dyslexia Easy Read block: cream, large font, wide letter/word/
/// line spacing, short lines, line-focus ruler, read aloud with
/// line highlighting, replay and slower buttons.
class EasyReadText extends StatefulWidget {
  final String text;
  final String title;
  const EasyReadText({super.key, required this.text, this.title = 'Asaan me'});
  @override
  State<EasyReadText> createState() => _EasyReadTextState();
}

class _EasyReadTextState extends State<EasyReadText> {
  int _focusLine = 0;
  bool _reading = false;
  Timer? _timer;

  List<String> get _lines => easyLines(widget.text);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _readAloud({bool slower = false}) async {
    final lines = _lines;
    if (lines.isEmpty) return;
    _timer?.cancel();
    setState(() {
      _reading = true;
      _focusLine = 0;
    });
    final oldSpeed = settings.voiceSpeed;
    if (slower) {
      settings.update(
        () => settings.voiceSpeed = (oldSpeed - 0.15).clamp(0.25, 0.8),
      );
    }
    // Highlight line by line while speaking the whole text.
    final perLine = slower ? 2600 : 1800;
    _timer = Timer.periodic(Duration(milliseconds: perLine), (t) {
      if (!mounted || _focusLine >= lines.length - 1) {
        t.cancel();
        if (mounted) setState(() => _reading = false);
        return;
      }
      setState(() => _focusLine++);
    });
    await say(lines.join('. '));
    if (slower) settings.update(() => settings.voiceSpeed = oldSpeed);
    _timer?.cancel();
    if (mounted) setState(() => _reading = false);
  }

  @override
  Widget build(BuildContext context) {
    final lines = _lines;
    if (lines.isEmpty) return const SizedBox.shrink();
    final easy = settings.mode == 'easy';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: KavachColors.cream,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: KavachColors.teal, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < lines.length; i++)
            Container(
              // Line-focus ruler: focused line gets a soft band.
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: i == _focusLine ? KavachColors.mint : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: Border(
                  left: BorderSide(
                    color: i == _focusLine
                        ? KavachColors.teal
                        : Colors.transparent,
                    width: 5,
                  ),
                ),
              ),
              child: Text(
                lines[i],
                style: TextStyle(
                  fontSize: (easy ? 24 : 21) * settings.fontScale,
                  height: 1.7,
                  letterSpacing: 1.2,
                  wordSpacing: 3,
                  fontWeight: i == _focusLine
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: KavachColors.ink,
                ),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: KavachColors.teal,
                    minimumSize: const Size.fromHeight(64),
                  ),
                  onPressed: _reading ? null : _readAloud,
                  icon: const Icon(Icons.volume_up, size: 30),
                  label: const Text(
                    'Padhkar sunao',
                    style: TextStyle(fontSize: 18),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: KavachColors.navy2,
                    minimumSize: const Size.fromHeight(64),
                  ),
                  onPressed: () => _readAloud(slower: true),
                  icon: const Icon(Icons.slow_motion_video, size: 30),
                  label: const Text(
                    'Dheere, phir se',
                    style: TextStyle(fontSize: 18),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _focusLine > 0
                      ? () => setState(() => _focusLine--)
                      : null,
                  icon: const Icon(Icons.arrow_upward),
                  label: const Text('Upar line'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _focusLine < lines.length - 1
                      ? () => setState(() => _focusLine++)
                      : null,
                  icon: const Icon(Icons.arrow_downward),
                  label: const Text('Neeche line'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
