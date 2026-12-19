import 'package:kavach_server/src/raksha/gemini_planner.dart';
import 'package:test/test.dart';

void main() {
  group('Gemini planner parse + safety', () {
    test('valid JSON plan parses with confirm step', () {
      final p = parseGeminiPlan(
        '{"title":"WhatsApp","spoken":"Plan ready",'
        '"steps":[{"action":"open_app","target":"WhatsApp","label":"WhatsApp kholo"},'
        '{"action":"confirm","target":"","label":"Haan confirm karo"},'
        '{"action":"tap_text","target":"Send","label":"Send dabao"}]}',
      );
      expect(p, isNotNull);
      expect(p!.action, 'agent_gemini');
      expect(p.steps.length, 3);
    });
    test('PIN step rejected, rules fallback', () {
      final p = parseGeminiPlan(
        '{"steps":[{"action":"type_text","target":"PIN","label":"PIN dalo"}]}',
      );
      expect(p, isNull);
    });
    test('unknown action rejected', () {
      expect(
        parseGeminiPlan('{"steps":[{"action":"hack","label":"x"}]}'),
        isNull,
      );
    });
    test('prompt carries goal, screen, safety rules', () {
      final prompt = buildGeminiPlannerPrompt(
        goal: 'Amma ko message karo',
        screenText: 'WhatsApp Chats Amma',
        language: 'hi',
      );
      expect(prompt, contains('Amma ko message karo'));
      expect(prompt, contains('NEVER enter PIN'));
    });
  });
}
