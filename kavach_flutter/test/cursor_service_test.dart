import 'package:flutter_test/flutter_test.dart';
import 'package:kavach/services/command_parser.dart';
import 'package:kavach/services/cursor_service.dart';

void main() {
  group('cursor speed', () {
    test('slow is slower than normal, normal slower than fast', () {
      expect(cursorDurationMs('slow'), greaterThan(cursorDurationMs('normal')));
      expect(cursorDurationMs('normal'), greaterThan(cursorDurationMs('fast')));
    });
    test('unknown speed falls back to normal', () {
      expect(cursorDurationMs('whatever'), cursorDurationMs('normal'));
      expect(cursorSpeedLabel('whatever'), 'Normal');
    });
    test('all speeds have labels', () {
      for (final speed in cursorSpeeds) {
        expect(cursorSpeedLabel(speed), isNotEmpty);
      }
    });
  });

  group('cursor voice command', () {
    test('cursor on variants', () {
      for (final text in [
        'cursor on',
        'cursor on karo',
        'cursor dikhao',
        'show cursor',
      ]) {
        expect(
          parseCommand(text).command,
          KavachCommand.cursorOn,
          reason: text,
        );
      }
    });
    test('cursor off variants win over generic words', () {
      for (final text in [
        'cursor off',
        'cursor off karo',
        'cursor band karo',
        'hide cursor',
      ]) {
        expect(
          parseCommand(text).command,
          KavachCommand.cursorOff,
          reason: text,
        );
      }
    });
  });
}
