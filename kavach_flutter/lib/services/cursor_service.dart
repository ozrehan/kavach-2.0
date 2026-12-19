import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'accessibility_service.dart';
import 'settings.dart';
import 'voice_service.dart';

/// Cursor speed choices shown in Settings and on the Task page.
const cursorSpeeds = ['slow', 'normal', 'fast'];

/// Animation time for one cursor move at the chosen speed.
int cursorDurationMs(String speed) => switch (speed) {
  'slow' => 1400,
  'fast' => 420,
  _ => 820,
};

String cursorSpeedLabel(String speed) => switch (speed) {
  'slow' => 'Dheere / Slow',
  'fast' => 'Tez / Fast',
  _ => 'Normal',
};

/// Floating visible cursor over other apps (Android overlay).
///
/// The cursor is visual only. The real tap still comes from the
/// Accessibility service, only after the user enables both
/// permissions. Everything fails soft on web/iOS or when a
/// permission is off, with a spoken honest explanation.
class CursorService {
  static const _channel = MethodChannel('kavach/cursor');

  Future<bool> _bool(String method, [Map<String, Object?>? args]) async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>(method, args) == true;
    } catch (_) {
      return false;
    }
  }

  /// True when "Display over other apps" is allowed for Kavach 2.0.
  Future<bool> canDrawOverlays() => _bool('canDrawOverlays');

  /// Opens the Android overlay-permission screen for Kavach 2.0.
  Future<bool> openOverlaySettings() => _bool('openOverlaySettings');

  Future<bool> show() => _bool('showCursor');

  Future<void> hide() async {
    await _bool('hideCursor');
  }

  /// True while the floating cursor is on screen.
  Future<bool> isShowing() => _bool('isShowingCursor');

  /// True on PIN/OTP/password screens: cursor hides, no tap happens.
  Future<bool> isSecureScreen() => _bool('isSecureScreen');

  /// Screen position (centre) of the item whose text contains [text].
  Future<({int x, int y})?> locateText(String text) async {
    if (kIsWeb) return null;
    try {
      final point = await _channel.invokeMethod<Map<Object?, Object?>>(
        'locateText',
        {'text': text},
      );
      if (point == null) return null;
      final x = point['x'];
      final y = point['y'];
      if (x is int && y is int) return (x: x, y: y);
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Smoothly move the cursor, pulse a click ring, then return.
  Future<bool> moveTo(int x, int y) => _bool('moveCursor', {
    'x': x,
    'y': y,
    'durationMs': cursorDurationMs(settings.cursorSpeed),
  });

  /// Demo: cursor visits the four screen corners, then hides.
  Future<bool> demo() async {
    final ok = await _bool('demoCursor', {
      'durationMs': cursorDurationMs(settings.cursorSpeed),
    });
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await hide();
    return ok;
  }

  /// Full Kaam Karo tap flow with visible cursor:
  /// locate -> narrate -> cursor moves -> ring pulse -> tap ->
  /// verify by reading the new screen -> cursor hides.
  /// Returns a spoken status line; never taps PIN/OTP screens.
  Future<String> tapTextWithCursor(String text) async {
    final target = text.trim();
    if (target.isEmpty) return 'Kya tap karna hai, woh bolo ya likho.';
    if (!await accessibilityService.isEnabled()) {
      return 'Pehle Accessibility Settings mein Kavach 2.0 ON karo. '
          'Tabhi main dusre app mein tap kar sakta hoon.';
    }
    if (await isSecureScreen()) {
      await hide();
      const msg =
          'Ye PIN ya password wali screen hai. Cursor band kar diya. '
          'PIN aap khud dalo, main kabhi nahi dalta.';
      await say(msg);
      return msg;
    }
    final point = await locateText(target);
    if (point == null) {
      final msg =
          '"$target" is screen par nahi mila. Naam check karke '
          'phir bolo.';
      await say(msg);
      return msg;
    }
    await say('Cursor "$target" par ja raha hai.');
    final moved = settings.cursorEnabled
        ? await moveTo(point.x, point.y)
        : false;
    if (!moved) {
      // No overlay permission: tap still works, just without cursor.
      final tapped = await accessibilityService.tapText(
        target,
        withCursor: false,
      );
      final msg = tapped ? '"$target" tap ho gaya.' : '"$target" tap nahi hua.';
      await say(msg);
      return msg;
    }
    final tapped = await accessibilityService.tapText(
      target,
      withCursor: false,
    );
    await Future<void>.delayed(const Duration(milliseconds: 650));
    await hide();
    if (!tapped) {
      final msg = 'Cursor gaya, lekin "$target" tap nahi hua.';
      await say(msg);
      return msg;
    }
    final after = await accessibilityService.readScreen();
    final msg = after.trim().isEmpty
        ? '"$target" tap ho gaya.'
        : '"$target" tap ho gaya. Nayi screen: ${after.trim()}';
    await say(msg);
    return msg;
  }
}

final cursorService = CursorService();
