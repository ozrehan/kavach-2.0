import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'settings.dart';

/// Level 2 control: Android AccessibilityService bridge.
///
/// Only works after the user turns Kavach 2.0 ON in Android Accessibility
/// Settings. Everything fails soft (false / empty) on web, iOS, or when
/// the permission is off, so Level 1 tasks never depend on it.
class AccessibilityService {
  static const _channel = MethodChannel('kavach/accessibility');

  Future<bool> _bool(String method, [Map<String, Object?>? args]) async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>(method, args) == true;
    } catch (_) {
      return false;
    }
  }

  /// True only when the user enabled Kavach 2.0 in Accessibility Settings.
  Future<bool> isEnabled() => _bool('isEnabled');

  /// Opens Android Accessibility Settings so the user can enable Kavach 2.0.
  Future<bool> openSettings() => _bool('openSettings');

  /// Visible text of the current screen, or '' if not enabled.
  Future<String> readScreen() async {
    if (kIsWeb) return '';
    try {
      return await _channel.invokeMethod<String>('readScreen') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Tap the on-screen item whose text contains [text]. With
  /// [withCursor] the floating cursor glides to it first (when the
  /// overlay permission is granted); the tap happens either way.
  /// Pass withCursor: false when the cursor was already moved there.
  Future<bool> tapText(String text, {bool? withCursor}) => _bool(
    'tapText',
    {'text': text, 'withCursor': withCursor ?? settings.cursorEnabled},
  );

  /// Scroll the current screen forward (cursor glides first when
  /// enabled in Settings and overlay permission is granted).
  Future<bool> scroll() =>
      _bool('scroll', {'withCursor': settings.cursorEnabled});

  Future<bool> scrollUp() => _bool('scrollUp');

  /// Visible elements: text, clickable, editable, bounds centre.
  Future<List<Map<String, Object?>>> readElements() async {
    if (kIsWeb) return const [];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('readElements');
      return [
        for (final e in raw ?? const [])
          if (e is Map) e.map((k, v) => MapEntry('$k', v)),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Type into the focused / first editable field. Never password.
  Future<bool> typeText(String text) => _bool('typeText', {'text': text});

  Future<bool> back() => _bool('back');
  Future<bool> home() => _bool('home');

  /// Launch an installed app by visible name or package id.
  Future<bool> openApp(String name) => _bool('openApp', {'name': name});
}

final accessibilityService = AccessibilityService();
