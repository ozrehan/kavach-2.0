// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/framing.dart';
import '../services/settings.dart';
import '../services/voice_service.dart';
import 'common.dart';

/// Guided camera framing card shown before capture: frame corners,
/// plain steps, and a spoken guide with haptic cue. Kavach 2.0 uses
/// photo capture (not a live stream), so guidance is before/after
/// the photo — stated honestly in the UI text.
class FramingGuide extends StatelessWidget {
  final String mode;
  const FramingGuide({super.key, required this.mode});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: KavachColors.mint, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CustomPaint(
            size: const Size(double.infinity, 110),
            painter: _FrameCornersPainter(),
            child: const Center(
              child: Icon(
                Icons.center_focus_strong,
                size: 44,
                color: KavachColors.teal,
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Paper seedha rakho. Phone upar seedha, ek haath doori. '
            'Poora frame bharo, steady rakho.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: KavachColors.ink,
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(Icons.volume_up),
            label: const Text(
              'Guide Suno',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            onPressed: () async {
              await HapticFeedback.mediumImpact();
              await SystemSound.play(SystemSoundType.click);
              await say(framingStepsSpoken(mode, settings.language));
            },
          ),
        ],
      ),
    );
  }
}

class _FrameCornersPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = KavachColors.teal
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    const len = 34.0;
    const inset = 6.0;
    final w = size.width;
    final h = size.height;
    // Top-left, top-right, bottom-left, bottom-right corners.
    canvas.drawLine(
      const Offset(inset, inset + len),
      const Offset(inset, inset),
      paint,
    );
    canvas.drawLine(
      const Offset(inset, inset),
      const Offset(inset + len, inset),
      paint,
    );
    canvas.drawLine(
      Offset(w - inset - len, inset),
      Offset(w - inset, inset),
      paint,
    );
    canvas.drawLine(
      Offset(w - inset, inset),
      Offset(w - inset, inset + len),
      paint,
    );
    canvas.drawLine(
      Offset(inset, h - inset - len),
      Offset(inset, h - inset),
      paint,
    );
    canvas.drawLine(
      Offset(inset, h - inset),
      Offset(inset + len, h - inset),
      paint,
    );
    canvas.drawLine(
      Offset(w - inset - len, h - inset),
      Offset(w - inset, h - inset),
      paint,
    );
    canvas.drawLine(
      Offset(w - inset, h - inset - len),
      Offset(w - inset, h - inset),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
