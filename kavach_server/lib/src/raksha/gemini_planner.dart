import 'dart:convert';

import 'task_planner.dart';

/// DeskPilot-style agent brain, mobile + hackathon-rules edition.
///
/// Loop: perceive screen (accessibility elements / screen text) ->
/// plan (Gemini when a key is configured, Dart rules otherwise) ->
/// visible cursor move -> tap/type/scroll -> verify screen -> retry ->
/// spoken progress, STOP anytime in the app.
///
/// The Gemini key is read only from server passwords (`geminiApiKey`
/// in passwords.yaml / Cloud secrets). It is never hardcoded, never
/// sent to the Flutter app, and never committed. Model name is
/// configurable via the `geminiModel` password entry.
const defaultGeminiModel = 'gemini-flash-latest';

const allowedAgentActions = <String>{
  'open_app',
  'tap_text',
  'type_text',
  'scroll',
  'scroll_up',
  'back',
  'home',
  'read_screen',
  'confirm',
  'done',
};

String buildGeminiPlannerPrompt({
  required String goal,
  required String screenText,
  required String language,
}) {
  final screen = screenText.length > 4000
      ? screenText.substring(0, 4000)
      : screenText;
  return '''
You are Kavach 2.0, a phone agent for blind, dyslexia and elderly users.
Goal (user language $language): $goal
Current phone screen text (accessibility): $screen

Reply ONLY JSON: {"title":"...","spoken":"...","steps":[{"action":"tap_text","target":"Send","label":"Send dabao"}]}
Allowed actions: ${allowedAgentActions.join(', ')}.
Rules: max 8 steps. Before send/call/pay/delete/submit/login add a
{"action":"confirm"} step. NEVER enter PIN, OTP, password, captcha,
or confirm payment. If goal needs those, steps must be empty and
spoken must refuse in simple Hindi/English mix.
''';
}

/// Parses Gemini JSON into a safe plan. Any unsafe/invalid output
/// returns null so the caller falls back to the Dart rules planner.
TaskPlanData? parseGeminiPlan(String raw) {
  try {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    final j = jsonDecode(raw.substring(start, end + 1));
    if (j is! Map) return null;
    final stepsRaw = j['steps'];
    if (stepsRaw is! List || stepsRaw.isEmpty || stepsRaw.length > 8) {
      return null;
    }
    final steps = <String>[];
    final params = <String>[];
    for (final s in stepsRaw) {
      if (s is! Map) return null;
      final action = '${s['action'] ?? ''}';
      if (!allowedAgentActions.contains(action)) return null;
      final target = '${s['target'] ?? ''}'.trim();
      final label = '${s['label'] ?? action}'.trim();
      final blob = '$action $target $label'.toLowerCase();
      if (blob.contains('pin') ||
          blob.contains('otp') ||
          blob.contains('password') ||
          blob.contains('captcha')) {
        return null;
      }
      steps.add(label);
      params.add('$action:$target');
    }
    return TaskPlanData(
      action: 'agent_gemini',
      title: '${j['title'] ?? 'Agent plan'}',
      steps: steps,
      safety: 'SAFE',
      spokenText:
          '${j['spoken'] ?? 'Plan taiyaar hai. Haan bolo to shuru karu.'}',
      params: params.join('|'),
    );
  } catch (_) {
    return null;
  }
}
