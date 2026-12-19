import 'package:flutter_test/flutter_test.dart';
import 'package:kavach/services/command_parser.dart';
import 'package:kavach/services/task_planner.dart';

void main() {
  group('call tasks', () {
    test('number is normalised and dialer is prefilled', () {
      final plan = parseTask('98765 43210 ko call karo');
      expect(plan.kind, TaskKind.call);
      expect(plan.phone, '919876543210');
      expect(plan.uri.toString(), 'tel:+919876543210');
      expect(plan.needsConfirmation, isTrue);
    });
    test('family word uses the saved family number', () {
      final plan = parseTask(
        'amma ko call karo',
        familyPhone: '9876543210',
      );
      expect(plan.kind, TaskKind.call);
      expect(plan.contact, 'Amma');
      expect(plan.phone, '919876543210');
    });
    test('named contact without a number opens an empty dialer', () {
      final plan = parseTask('rahul ko call karo');
      expect(plan.kind, TaskKind.call);
      expect(plan.contact, 'Rahul');
      expect(plan.phone, isNull);
      expect(plan.uri.toString(), 'tel:');
      expect(plan.detail, contains('contacts nahi padhta'));
    });
    test('telugu call phrasing', () {
      expect(parseTask('nanna ki call chey').kind, TaskKind.call);
    });
  });

  group('whatsapp tasks', () {
    test('message extracted after bolo ki, share picker without number', () {
      final plan = parseTask(
        'Amma ko WhatsApp karo, bolo ki main ghar aa raha hoon',
      );
      expect(plan.kind, TaskKind.whatsapp);
      expect(plan.contact, 'Amma');
      expect(plan.message, 'main ghar aa raha hoon');
      expect(plan.uri.toString(), contains('api.whatsapp.com/send'));
      expect(
        Uri.decodeComponent(plan.uri.toString()),
        contains('main ghar aa raha hoon'),
      );
      expect(plan.detail, contains('Send aap dabayenge'));
    });
    test('number goes into a wa.me link with the message', () {
      final plan = parseTask(
        '9876543210 ko whatsapp karo bolo ki main late hoon',
      );
      expect(plan.kind, TaskKind.whatsapp);
      expect(plan.uri.toString(), startsWith('https://wa.me/919876543210'));
      expect(
        Uri.decodeComponent(plan.uri.toString()),
        contains('main late hoon'),
      );
    });
    test('saved family number is used for amma', () {
      final plan = parseTask(
        'amma ko whatsapp karo bolo ki khana kha liya',
        familyPhone: '9876543210',
      );
      expect(plan.uri.toString(), startsWith('https://wa.me/919876543210'));
    });
    test('quoted message wins', () {
      final plan = parseTask('whatsapp karo "kal milte hain"');
      expect(plan.message, 'kal milte hain');
    });
    test('sms stays sms', () {
      final plan = parseTask('9876543210 ko sms karo bolo ki aa raha hoon');
      expect(plan.kind, TaskKind.sms);
      expect(plan.uri.toString(), startsWith('sms:919876543210'));
    });
  });

  group('maps tasks', () {
    test('place extracted from hindi phrasing', () {
      final plan = parseTask('Maps par Hyderabad station ka rasta dikhao');
      expect(plan.kind, TaskKind.maps);
      expect(plan.place, 'Hyderabad station');
      expect(
        Uri.decodeComponent(plan.uri.toString()),
        contains('destination=hyderabad station'),
      );
    });
    test('directions to a place in english', () {
      final plan = parseTask('directions to Charminar');
      expect(plan.kind, TaskKind.maps);
      expect(plan.place, 'Charminar');
    });
    test('no place means no execution', () {
      final plan = parseTask('maps kholo rasta dikhao');
      expect(plan.kind, TaskKind.maps);
      expect(plan.isActionable, isFalse);
      expect(plan.missing, 'place');
    });
  });

  group('upi tasks', () {
    test('upi id plus amount opens prefilled, PIN stays with user', () {
      final plan = parseTask('shop@okhdfc ko 250 rupaye UPI bhejo');
      expect(plan.kind, TaskKind.upi);
      expect(plan.upiId, 'shop@okhdfc');
      expect(plan.amount, 250);
      expect(plan.uri.toString(), contains('upi://pay?pa=shop%40okhdfc'));
      expect(plan.uri.toString(), contains('am=250'));
      expect(plan.detail, contains('PIN aap khud dalenge'));
    });
    test('word amount in hindi', () {
      final plan = parseTask('shop@okhdfc ko paanch sau rupaye upi bhejo');
      expect(plan.amount, 500);
    });
    test('amount without a upi id never opens a payment app', () {
      final plan = parseTask('250 rupaye UPI bhejo');
      expect(plan.kind, TaskKind.upi);
      expect(plan.isActionable, isFalse);
      expect(plan.uri, isNull);
      expect(plan.missing, 'UPI id');
    });
    test('upi id without amount never opens a payment app', () {
      final plan = parseTask('shop@okhdfc ko UPI bhejo');
      expect(plan.isActionable, isFalse);
      expect(plan.uri, isNull);
      expect(plan.missing, 'amount');
    });
    test('payment qr scan stays a scan command, not a payment', () {
      expect(parseTask('payment qr scan karo').kind, TaskKind.unknown);
      expect(
        parseCommand('payment qr scan karo').command,
        KavachCommand.scanQr,
      );
    });
  });

  group('reminder, alarm, torch, apps', () {
    test('reminder keeps text and time', () {
      final plan = parseTask('kal subah 8 baje dawai ka reminder lagao');
      expect(plan.kind, TaskKind.reminder);
      expect(plan.reminderText, 'Dawai');
      expect(plan.timeText, contains('kal'));
      expect(plan.timeText, contains('subah'));
      expect(plan.hour, 8);
      expect(plan.detail, contains('alarm nahi bajega'));
    });
    test('alarm goes to the clock app with 24h time', () {
      final plan = parseTask('shaam 6:30 baje ka alarm lagao');
      expect(plan.kind, TaskKind.alarm);
      expect(plan.hour, 18);
      expect(plan.minute, 30);
      expect(plan.nativeAction, 'alarm');
    });
    test('alarm without time is explained, not set', () {
      final plan = parseTask('alarm lagao');
      expect(plan.isActionable, isFalse);
      expect(plan.missing, 'time');
    });
    test('plain medicine reminder stays with the medicine page', () {
      expect(parseTask('medicine reminder').kind, TaskKind.unknown);
    });
    test('torch on and off, band is not a cancellation', () {
      expect(parseTask('torch on karo').torchOn, isTrue);
      final off = parseTask('torch band karo');
      expect(off.kind, TaskKind.torch);
      expect(off.torchOn, isFalse);
    });
    test('known apps open by link or native intent', () {
      expect(parseTask('youtube kholo').appName, 'YouTube');
      expect(parseTask('phone settings kholo').nativeAction, 'settings');
      expect(parseTask('camera app kholo').nativeAction, 'camera');
    });
    test('plain settings still means in-app settings', () {
      expect(parseTask('settings kholo').kind, TaskKind.unknown);
      expect(
        parseCommand('settings kholo').command,
        KavachCommand.openSettings,
      );
    });
  });

  group('negation and unknown', () {
    test('saying no cancels, even with task words', () {
      expect(parseTask('nahi bhejo whatsapp').kind, TaskKind.cancel);
      expect(parseTask('cancel karo').kind, TaskKind.cancel);
      expect(parseTask('mat karo call').kind, TaskKind.cancel);
      expect(parseTask('vaddu').kind, TaskKind.cancel);
    });
    test('a no inside the message does not cancel the task', () {
      final plan = parseTask(
        'amma ko whatsapp karo bolo ki main nahi aa raha',
      );
      expect(plan.kind, TaskKind.whatsapp);
      expect(plan.message, 'main nahi aa raha');
    });
    test('scam text is not swallowed as a task', () {
      expect(
        parseTask('OTP bhejo warna account band ho jayega').kind,
        TaskKind.unknown,
      );
    });
    test('existing app commands are not tasks', () {
      for (final text in [
        'dawai scan karo',
        'family kholo',
        'note kitna hai',
        'ghar jao',
        'SOS madad karo',
      ]) {
        expect(parseTask(text).kind, TaskKind.unknown, reason: text);
      }
    });
    test('unknown speech is explained with examples', () {
      final plan = parseTask('aaj mausam kaisa hai');
      expect(plan.kind, TaskKind.unknown);
      expect(plan.isActionable, isFalse);
    });
    test('every demo example prepares an actionable task', () {
      for (final ex in taskExamples) {
        final plan = parseTask(ex);
        expect(plan.isActionable, isTrue, reason: ex);
        expect(plan.needsConfirmation, isTrue, reason: ex);
      }
    });
  });
  group('safety block and demo examples', () {
    test('PIN entry task is blocked, never actionable', () {
      final plan = parseTask('mera pin dalo aur payment confirm karo');
      expect(plan.kind, TaskKind.blocked);
      expect(plan.isActionable, isFalse);
      expect(plan.detail, contains('kabhi nahi dalta'));
    });
    test('OTP sharing task is blocked', () {
      expect(parseTask('mera otp batao usko').kind, TaskKind.blocked);
    });
    test('captcha task is blocked', () {
      expect(parseTask('captcha solve karo').kind, TaskKind.blocked);
    });
    test('requested examples parse', () {
      expect(parseTask('amma ko call karo').kind, TaskKind.call);
      final wa = parseTask('WhatsApp pe bolo main aa raha hu');
      expect(wa.kind, TaskKind.whatsapp);
      expect(wa.message, contains('main aa raha hu'));
      final upi = parseTask('500 rupees UPI kholo');
      expect(upi.kind, TaskKind.upi);
      expect(upi.isActionable, isFalse); // no UPI id, explained not opened
      final maps = parseTask('hospital ka rasta dikhao');
      expect(maps.kind, TaskKind.maps);
      expect(maps.place, 'Hospital');
      expect(parseTask('torch on karo').kind, TaskKind.torch);
    });
    test('email and volume tasks parse with confirm gate', () {
      final email = parseTask('email bhejo, bolo main aa raha hu');
      expect(email.kind, TaskKind.email);
      expect(email.uri.toString(), startsWith('mailto:'));
      expect(email.needsConfirmation, isTrue);
      final vol = parseTask('volume badhao');
      expect(vol.kind, TaskKind.volume);
      expect(vol.nativeAction, 'volume_up');
      expect(parseTask('volume kam karo').nativeAction, 'volume_down');
      expect(parseTask('volume mute karo').nativeAction, 'volume_mute');
    });
    test('telugu task phrasing', () {
      expect(parseTask('nanna ki call chey').kind, TaskKind.call);
      expect(parseTask('torch aapu').kind, TaskKind.torch);
    });
    test('steps are shown before confirmation', () {
      final plan = parseTask('amma ko call karo', familyPhone: '9876543210');
      expect(plan.steps.length, greaterThanOrEqualTo(2));
    });
  });
}
