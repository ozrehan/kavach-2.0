import 'package:kavach_server/src/raksha/task_planner.dart';
import 'package:kavach_server/src/raksha/website_planner.dart';
import 'package:test/test.dart';

void main() {
  group('agent multi-step planner', () {
    test('whatsapp agent task has confirm step', () {
      final p = planTaskCommand(
        'whatsapp me amma ko message karo, bolo main aa raha hu',
      );
      expect(p.action, 'agent_whatsapp');
      expect(p.steps.join(' '), contains('confirm'));
    });
    test('website goal', () {
      expect(planTaskCommand('website kholo wikipedia.org').action, 'website');
    });
    test('search in app', () {
      expect(
        planTaskCommand('youtube kholo bhajan search karo').action,
        'agent_search',
      );
    });
    test('pin still blocked', () {
      expect(planTaskCommand('upi pin dalo').safety, 'BLOCKED');
    });
  });
  group('website planner', () {
    test('open site', () {
      final p = planWebsiteCommand('website kholo wikipedia.org');
      expect(p.action, 'website_open');
      expect(p.params, contains('wikipedia.org'));
    });
    test('login click needs confirm', () {
      expect(
        planWebsiteCommand('login button dabao').safety,
        'NEEDS_CONFIRM',
      );
    });
    test('password blocked', () {
      expect(
        planWebsiteCommand('password dalo login karo').safety,
        'BLOCKED',
      );
    });
    test('summary and prices', () {
      expect(
        planWebsiteCommand('page summary sunao').action,
        'website_summary',
      );
      expect(planWebsiteCommand('price batao').action, 'website_prices');
    });
  });
}
