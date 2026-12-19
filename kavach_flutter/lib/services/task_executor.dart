import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../client.dart';
import 'settings.dart';
import 'task_planner.dart';
import 'torch_service.dart';

/// Runs a confirmed [TaskPlan]. External apps are only opened with the
/// details filled in; the final send, call or PIN stays with the user.
/// Returns a short status line to show and speak.
Future<String> executeTask(TaskPlan plan) async {
  switch (plan.kind) {
    case TaskKind.torch:
      final ok = await torchService.setOn(plan.torchOn ?? true);
      return ok
          ? (plan.torchOn == true ? 'Torch on ho gayi.' : 'Torch band ho gayi.')
          : 'Torch nahi chali.';
    case TaskKind.reminder:
      try {
        await client.raksha.addReminder(
          plan.reminderText ?? 'Reminder',
          plan.timeText ?? '',
          settings.language,
        );
        return 'Reminder save ho gaya: ${plan.reminderText}, '
            '${plan.timeText}.';
      } catch (_) {
        return 'Reminder save nahi hua. Server chal raha hai kya?';
      }
    case TaskKind.alarm:
    case TaskKind.volume:
    case TaskKind.openApp:
      if (plan.nativeAction != null) {
        final ok = await _openNative(plan);
        if (ok) return '${plan.title} — app khul gaya.';
        if (plan.uri == null) {
          return 'Ye phone par khulega. Yahan nahi khula.';
        }
      }
      return _openUri(plan);
    case TaskKind.call:
    case TaskKind.whatsapp:
    case TaskKind.sms:
    case TaskKind.email:
    case TaskKind.maps:
    case TaskKind.upi:
      return _openUri(plan);
    case TaskKind.blocked:
      return plan.detail;
    case TaskKind.cancel:
      return 'Cancel ho gaya. Kuch nahi kiya.';
    case TaskKind.unknown:
      return plan.detail;
  }
}

Future<String> _openUri(TaskPlan plan) async {
  final uri = plan.uri;
  if (uri == null) return 'Ye kaam yahan nahi khula.';
  try {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (ok) return _openedText(plan);
  } catch (_) {
    // Fall through to the fallback link below.
  }
  final fallback = plan.fallbackUri;
  if (fallback != null) {
    try {
      final ok = await launchUrl(
        fallback,
        mode: LaunchMode.externalApplication,
      );
      if (ok) return _openedText(plan);
    } catch (_) {
      // Reported below.
    }
  }
  return 'App nahi khula. Phone par woh app hai kya, check karo.';
}

String _openedText(TaskPlan plan) => switch (plan.kind) {
  TaskKind.whatsapp =>
    'WhatsApp khul gaya. Message check karke '
        'Send aap dabayen.',
  TaskKind.sms => 'SMS app khul gaya. Send aap dabayen.',
  TaskKind.email => 'Email app khul gaya. Send aap dabayen.',
  TaskKind.call => 'Dialer khul gaya. Call button aap dabayen.',
  TaskKind.maps => 'Maps khul gaya. Start aap dabayen.',
  TaskKind.upi =>
    'UPI app khul gaya. Naam aur amount check karke '
        'PIN aap khud dalen.',
  _ => '${plan.title} — khul gaya.',
};

/// Settings, camera, clock and alarm have no reliable web link, so they
/// go through the small Android intent channel in MainActivity.
Future<bool> _openNative(TaskPlan plan) async {
  if (kIsWeb) return false;
  try {
    const channel = MethodChannel('kavach/intents');
    final ok = await channel.invokeMethod<bool>('open', {
      'action': plan.nativeAction,
      'hour': plan.hour,
      'minute': plan.minute,
      'label': plan.reminderText ?? plan.title,
    });
    return ok == true;
  } catch (_) {
    return false;
  }
}
