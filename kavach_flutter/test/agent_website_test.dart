import 'package:flutter_test/flutter_test.dart';
import 'package:kavach/services/agent_planner.dart';
import 'package:kavach/services/dyslexia_agent.dart';
import 'package:kavach/services/website_planner.dart';

void main() {
  group('agent planner', () {
    test('WhatsApp named contact is multi-step with confirm gate', () {
      final plan = parseAgentTask(
        'WhatsApp me Amma ko message karo, bolo main ghar aa raha hu',
      );
      expect(plan.isActionable, isTrue);
      expect(plan.steps.length, greaterThanOrEqualTo(5));
      expect(
        plan.steps.any((s) => s.action == AgentAction.confirmGate),
        isTrue,
      );
      expect(plan.safety, 'NEEDS_CONFIRM');
    });

    test('search in app plan', () {
      final plan = parseAgentTask('YouTube kholo aur bhajan search karo');
      expect(plan.steps.first.action, AgentAction.openApp);
      expect(
        plan.steps.any((s) => s.action == AgentAction.typeText),
        isTrue,
      );
    });

    test('settings tap plan', () {
      final plan = parseAgentTask('Settings kholo aur Wi-Fi dabao');
      expect(plan.steps.any((s) => s.action == AgentAction.tapText), isTrue);
    });

    test('generic sequence tap then type', () {
      final plan = parseAgentTask('Search dabao phir dawai likho');
      expect(plan.steps.length, 2);
      expect(plan.steps.last.action, AgentAction.typeText);
    });

    test('PIN task blocked', () {
      final plan = parseAgentTask('Mera UPI PIN dalo aur pay karo');
      expect(plan.isBlocked, isTrue);
      expect(plan.isActionable, isFalse);
    });

    test('stop command detected', () {
      expect(isStopCommand('ruko'), isTrue);
      expect(isStopCommand('stop'), isTrue);
      expect(isStopCommand('WhatsApp kholo'), isFalse);
    });

    test('website goal routes to website', () {
      final plan = parseAgentTask('Website kholo wikipedia.org');
      expect(plan.steps.first.action, AgentAction.openWebsite);
    });
  });

  group('website planner', () {
    test('open website normalizes url', () {
      final cmd = parseWebsiteCommand('Website kholo wikipedia.org');
      expect(cmd.action, WebsiteAction.open);
      expect(cmd.url, 'https://wikipedia.org');
    });

    test('read page', () {
      expect(
        parseWebsiteCommand('Is page ko padho').action,
        WebsiteAction.readPage,
      );
    });

    test('login click needs confirm', () {
      final cmd = parseWebsiteCommand('Login button dabao');
      expect(cmd.action, WebsiteAction.clickText);
      expect(cmd.needsConfirm, isTrue);
    });

    test('search type extracts text', () {
      final cmd = parseWebsiteCommand('Search me dawai likho');
      expect(cmd.action, WebsiteAction.typeSearch);
      expect(cmd.text, contains('dawai'));
    });

    test('password entry blocked', () {
      expect(
        parseWebsiteCommand('Password dalo aur login karo').action,
        WebsiteAction.blocked,
      );
    });

    test('js click builder escapes and targets text', () {
      final js = jsClickByText('Login');
      expect(js, contains('login'));
      expect(js, contains('click()'));
    });

    test('js type never targets password', () {
      final js = jsTypeSearch('dawai');
      expect(js, contains("f.type === 'password'"));
    });
  });

  group('dyslexia easy read', () {
    test('easyLines short lines and simplify', () {
      final lines = easyLines(
        'Please utilize this information immediately. '
        'The medicine is required approximately now.',
      );
      expect(lines, isNotEmpty);
      expect(lines.every((l) => l.split(' ').length <= 7), isTrue);
      expect(lines.join(' '), contains('use'));
      expect(lines.join(' '), isNot(contains('utilize')));
    });
    test('chunkSteps one step at a time', () {
      final chunks = chunkSteps([
        'WhatsApp khulega aur Amma ki chat dhundhkar tap hoga',
        'Send se pehle confirm hoga',
      ]);
      expect(chunks.length, 2);
      expect(chunks.first.join(' '), contains('WhatsApp'));
    });
    test('spelling correction help', () {
      expect(correctSpelling('watsapp serch karo'), 'WhatsApp search karo');
      expect(correctSpelling('amma ko bolo'), 'amma ko bolo');
    });
    test('easy and voice typing intent', () {
      expect(wantsEasyHelp('ye page asaan me padho'), isTrue);
      expect(wantsVoiceTyping('form bhar do, likhna mushkil hai'), isTrue);
    });
  });
}
