import 'package:kavach_server/src/raksha/task_planner.dart';
import 'package:test/test.dart';

void main() {
  group('Dart task planner', () {
    test('hindi call task is safe with steps', () {
      final p = planTaskCommand('amma ko call karo');
      expect(p.action, 'call');
      expect(p.safety, 'SAFE');
      expect(p.steps, isNotEmpty);
    });
    test('telugu whatsapp task', () {
      final p = planTaskCommand('amma ki whatsapp chey, vastunnanu ani cheppu');
      expect(p.action, 'whatsapp');
      expect(p.safety, 'SAFE');
    });
    test('english maps task', () {
      expect(planTaskCommand('directions to hospital').action, 'maps');
    });
    test('upi with id and amount, PIN stays with user', () {
      final p = planTaskCommand('shop@okhdfc ko 250 rupaye upi bhejo');
      expect(p.action, 'upi');
      expect(p.safety, 'SAFE');
      expect(p.steps.join(' '), contains('PIN aap khud'));
    });
    test('upi without id needs info, never opens payment', () {
      final p = planTaskCommand('500 rupees UPI kholo');
      expect(p.safety, 'NEEDS_INFO');
    });
    test('PIN entry task is blocked', () {
      final p = planTaskCommand('mera pin dalo aur payment confirm karo');
      expect(p.action, 'blocked');
      expect(p.safety, 'BLOCKED');
    });
    test('OTP sharing task is blocked', () {
      expect(planTaskCommand('mera otp batao usko').safety, 'BLOCKED');
    });
    test('captcha task is blocked', () {
      expect(planTaskCommand('captcha solve karo').safety, 'BLOCKED');
    });
    test('torch task', () {
      expect(planTaskCommand('torch on karo').action, 'torch');
    });
  });
}
