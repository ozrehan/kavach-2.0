import 'dart:async';

import 'package:url_launcher/url_launcher.dart';

import 'accessibility_service.dart';
import 'agent_planner.dart';
import 'cursor_service.dart';
import 'voice_service.dart';

enum AgentStepState { pending, running, done, failed, skipped }

class AgentProgress {
  final int index;
  final AgentStepState state;
  final String message;
  const AgentProgress(this.index, this.state, this.message);
}

/// Multi-step phone agent loop:
/// perceive -> decide -> cursor moves -> act -> verify -> next.
/// Stops anytime, max steps + timeout, confirm gate before
/// send/call/pay/delete, honest fail + ask user.
class AgentExecutor {
  bool _stopped = false;
  static const maxSteps = 12;
  static const stepTimeout = Duration(seconds: 20);

  void stop() => _stopped = true;
  bool get stopped => _stopped;

  Future<String> run(
    AgentPlan plan, {
    required void Function(AgentProgress) onProgress,
    required Future<bool> Function(AgentStep step) confirm,
  }) async {
    _stopped = false;
    if (plan.isBlocked) {
      await say(plan.spoken);
      return plan.spoken;
    }
    if (!await accessibilityService.isEnabled()) {
      // Level-1 fallback: still DO what is possible without the
      // permission (open target app/site ready-filled), then say
      // honestly which part needs Accessibility. Never just refuse.
      var opened = false;
      for (final s in plan.steps) {
        if (s.action == AgentAction.openApp && (s.target ?? '').isNotEmpty) {
          opened = await _openKnownApp(s.target!) || opened;
        }
      }
      final msg = opened
          ? 'App khol diya. Andar tap/type ke liye Accessibility Settings '
                'mein Kavach 2.0 ON karo, phir agent khud karega.'
          : 'Phone control ke liye Accessibility Settings mein Kavach 2.0 '
                'ON karo. Bina permission ke main dusre app ke andar tap '
                'nahi kar sakta. Kaam Karo se app ready-filled khul sakta hai.';
      await say(msg);
      return msg;
    }
    await say(plan.spoken);
    final steps = plan.steps.take(maxSteps).toList();
    for (var i = 0; i < steps.length; i++) {
      if (_stopped) return _finish('Ruk gaya. Aage kuch nahi kiya.');
      final step = steps[i];
      onProgress(AgentProgress(i, AgentStepState.running, step.label));
      await say(step.label);
      try {
        final ok = await _runStep(step, confirm).timeout(stepTimeout);
        if (_stopped) return await _finish('Ruk gaya. Aage kuch nahi kiya.');
        onProgress(
          AgentProgress(
            i,
            ok ? AgentStepState.done : AgentStepState.failed,
            ok ? step.label : '${step.label} — nahi hua',
          ),
        );
        if (!ok) {
          // One alternate try: scroll to reveal, then retry tap once.
          var recovered = false;
          if (step.action == AgentAction.tapText && step.target != null) {
            await accessibilityService.scroll();
            await Future<void>.delayed(const Duration(milliseconds: 700));
            recovered = await _tap(step.target!);
            if (recovered) {
              onProgress(AgentProgress(i, AgentStepState.done, step.label));
            }
          }
          if (!recovered) {
            final screen = await accessibilityService.readScreen();
            final msg =
                'Step ${i + 1} nahi hua: ${step.label}. '
                'Screen par hai: ${screen.isEmpty ? 'kuch padh nahi paya' : screen}. '
                'Aap batao aage kya karu, ya STOP dabao.';
            await say(msg);
            return msg;
          }
        }
        // Verify: expected text should appear after the action.
        if (step.expectText != null) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          final screen = (await accessibilityService.readScreen())
              .toLowerCase();
          if (!screen.contains(step.expectText!.toLowerCase())) {
            // Not fatal: many apps use icons without text labels.
            onProgress(
              AgentProgress(
                i,
                AgentStepState.done,
                '${step.label} (verify text nahi mila, aage badha)',
              ),
            );
          }
        }
      } on TimeoutException {
        onProgress(AgentProgress(i, AgentStepState.failed, step.label));
        const msg = 'Step me zyada time laga. Ruk gaya. Aap check karo.';
        await say(msg);
        return msg;
      }
      await Future<void>.delayed(const Duration(milliseconds: 450));
    }
    return _finish('Kaam ho gaya. ${plan.title} complete.');
  }

  Future<String> _finish(String msg) async {
    await cursorService.hide();
    await say(msg);
    return msg;
  }

  Future<bool> _tap(String target) async {
    if (needsConfirmLabel(target)) return false; // gate handles these
    final status = await cursorService.tapTextWithCursor(target);
    return status.contains('tap ho gaya');
  }

  Future<bool> _runStep(
    AgentStep step,
    Future<bool> Function(AgentStep) confirm,
  ) async {
    if (await cursorService.isSecureScreen()) {
      await cursorService.hide();
      await say('PIN ya password screen hai. Main ruk gaya, PIN aap dalo.');
      _stopped = true;
      return false;
    }
    switch (step.action) {
      case AgentAction.openApp:
        return accessibilityService.openApp(step.target ?? '');
      case AgentAction.wait:
        await Future<void>.delayed(const Duration(milliseconds: 1400));
        return true;
      case AgentAction.tapText:
        if (step.needsConfirm || needsConfirmLabel(step.target ?? '')) {
          final yes = await confirm(step);
          if (!yes) {
            _stopped = true;
            return false;
          }
        }
        return _tapDirect(step.target ?? '');
      case AgentAction.typeText:
        return accessibilityService.typeText(step.text ?? '');
      case AgentAction.scroll:
        return accessibilityService.scroll();
      case AgentAction.back:
        return accessibilityService.back();
      case AgentAction.home:
        return accessibilityService.home();
      case AgentAction.readScreen:
        final text = await accessibilityService.readScreen();
        await say(text.isEmpty ? 'Screen par kuch nahi mila.' : text);
        return true;
      case AgentAction.confirmGate:
        final yes = await confirm(step);
        if (!yes) {
          _stopped = true;
          return false;
        }
        // After explicit Haan, tap the gated target (e.g. Send).
        return _tapDirect(step.target ?? 'Send');
      case AgentAction.openWebsite:
      case AgentAction.blocked:
      case AgentAction.unknown:
        return false;
    }
  }

  Future<bool> _tapDirect(String target) async {
    if (target.isEmpty) return false;
    final status = await cursorService.tapTextWithCursor(target);
    return status.contains('tap ho gaya');
  }
}

final agentExecutor = AgentExecutor();

/// Level-1 app opening by well-known scheme, no permission needed.
Future<bool> _openKnownApp(String name) async {
  final n = name.toLowerCase();
  final uri = n.contains('whatsapp')
      ? Uri.parse('https://wa.me/')
      : n.contains('map')
      ? Uri.parse('https://maps.google.com')
      : n.contains('youtube')
      ? Uri.parse('https://www.youtube.com')
      : n.contains('gmail') || n.contains('mail')
      ? Uri.parse('mailto:')
      : n.contains('phone') || n.contains('call')
      ? Uri.parse('tel:')
      : null;
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
