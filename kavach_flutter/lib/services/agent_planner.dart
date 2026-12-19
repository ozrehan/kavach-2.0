/// Total-control agent planner (Flutter, local fallback).
///
/// Turns one spoken/typed goal into a multi-step plan the executor
/// loop runs: perceive screen -> act -> verify -> next step.
/// Safety is hard: PIN/OTP/password/captcha/payment-confirm/delete
/// without confirm are never executed by Kavach 2.0.
enum AgentAction {
  openApp,
  tapText,
  typeText,
  scroll,
  back,
  home,
  wait,
  readScreen,
  confirmGate,
  openWebsite,
  blocked,
  unknown,
}

class AgentStep {
  final AgentAction action;
  final String label;
  final String? target;
  final String? text;
  final String? expectText;
  final bool needsConfirm;
  const AgentStep(
    this.action,
    this.label, {
    this.target,
    this.text,
    this.expectText,
    this.needsConfirm = false,
  });
}

class AgentPlan {
  final String goal;
  final String title;
  final List<AgentStep> steps;
  final String safety; // SAFE | NEEDS_CONFIRM | BLOCKED | NEEDS_INFO
  final String spoken;
  const AgentPlan({
    required this.goal,
    required this.title,
    required this.steps,
    required this.safety,
    required this.spoken,
  });
  bool get isBlocked => safety == 'BLOCKED';
  bool get isActionable => steps.isNotEmpty && !isBlocked;
}

const agentExamples = <String>[
  'WhatsApp me Amma ko message karo, bolo main ghar aa raha hu',
  'YouTube kholo aur bhajan search karo',
  'Settings kholo aur Wi-Fi dabao',
  'Website kholo wikipedia.org',
  'Search dabao phir dawai likho',
];

const _blocked = [
  'pin dalo',
  'pin daalo',
  'enter pin',
  'otp dalo',
  'otp daalo',
  'enter otp',
  'otp batao',
  'captcha',
  'password dalo',
  'enter password',
  'payment confirm',
  'confirm payment',
  'khud pay karo',
  'secretly',
  'chupke se',
  'bina bataye',
];

bool isStopCommand(String raw) {
  final t = raw.trim().toLowerCase();
  return [
    'ruko',
    'ruk jao',
    'stop',
    'band karo',
    'cancel',
    'mat karo',
    'vaddu',
    'aagu',
    'bas karo',
  ].any((w) => t == w || t.startsWith('$w '));
}

bool needsConfirmLabel(String label) {
  final t = label.toLowerCase();
  return [
    'send',
    'bhejo',
    'call',
    'pay',
    'payment',
    'delete',
    'hatao',
    'submit',
    'order',
    'book',
    'login',
    'sign in',
    'checkout',
  ].any(t.contains);
}

String? _after(String t, List<String> markers) {
  for (final m in markers) {
    final i = t.indexOf(m);
    if (i >= 0) {
      final rest = t.substring(i + m.length).trim();
      if (rest.isNotEmpty) return rest;
    }
  }
  return null;
}

String _clean(String s) => s
    .replaceAll(RegExp(r'\b(karo|kar do|dabao|likho|search karo)\b'), '')
    .trim();

AgentPlan parseAgentTask(String raw) {
  final goal = raw.trim();
  final t = goal.toLowerCase();
  AgentPlan blocked() => AgentPlan(
    goal: goal,
    title: 'Ye kaam Kavach 2.0 nahi karega',
    steps: const [
      AgentStep(AgentAction.blocked, 'PIN/OTP/password sirf aap dalenge'),
      AgentStep(AgentAction.blocked, 'Captcha Kavach 2.0 solve nahi karta'),
    ],
    safety: 'BLOCKED',
    spoken:
        'Nahi. PIN, OTP, password ya captcha Kavach 2.0 kabhi nahi dalta. '
        'Ye sirf aap khud karenge. Koi maange to scam samjho.',
  );
  if (goal.isEmpty) {
    return AgentPlan(
      goal: goal,
      title: 'Kaam bolo',
      steps: const [],
      safety: 'NEEDS_INFO',
      spoken:
          'Bolo kya kaam karna hai. Jaise WhatsApp me Amma ko message karo.',
    );
  }
  if (_blocked.any(t.contains) ||
      ((t.contains('pin') || t.contains('otp') || t.contains('password')) &&
          (t.contains('dalo') || t.contains('enter') || t.contains('type')))) {
    return blocked();
  }
  if (isStopCommand(t)) {
    return AgentPlan(
      goal: goal,
      title: 'Ruk gaya',
      steps: const [],
      safety: 'SAFE',
      spoken: 'Ruk gaya. Kuch nahi kiya.',
    );
  }

  AgentPlan make(String title, List<AgentStep> steps) {
    final confirm = steps.any((s) => s.needsConfirm);
    return AgentPlan(
      goal: goal,
      title: title,
      steps: steps,
      safety: confirm ? 'NEEDS_CONFIRM' : 'SAFE',
      spoken:
          '$title. ${steps.map((s) => s.label).join('. ')}. '
          'Beech me rokna ho to STOP dabao ya ruko bolo.',
    );
  }

  // Website goal -> Website page handles it inside the app.
  final urlMatch = RegExp(
    r'([a-z0-9-]+\.(?:com|org|in|net|gov\.in|co\.in)(?:/\S*)?)',
  ).firstMatch(t);
  if (t.contains('website') || t.contains('site kholo') || urlMatch != null) {
    final url = urlMatch?.group(1) ?? 'wikipedia.org';
    return make('Website control: $url', [
      AgentStep(
        AgentAction.openWebsite,
        'Website $url app ke andar khulegi',
        target: url,
      ),
      const AgentStep(AgentAction.readScreen, 'Page padhkar sunaya jayega'),
      const AgentStep(AgentAction.tapText, 'Bolo kaunsa button dabana hai'),
    ]);
  }

  // WhatsApp named contact, multi-step inside the app.
  if (t.contains('whatsapp')) {
    final contact =
        RegExp(r'([a-z]{2,})\s+ko').firstMatch(t)?.group(1) ?? 'Amma';
    final name = contact[0].toUpperCase() + contact.substring(1);
    var message = _after(t, ['bolo ki ', 'bolo ', 'likho ki ', 'likho ']) ?? '';
    message = message.isEmpty ? 'Namaste' : message;
    return make('WhatsApp par $name ko message', [
      const AgentStep(
        AgentAction.openApp,
        'WhatsApp khulega',
        target: 'WhatsApp',
      ),
      const AgentStep(AgentAction.wait, 'Screen load hone ka wait'),
      AgentStep(
        AgentAction.tapText,
        '$name ki chat dhundhkar tap',
        target: name,
        expectText: 'message',
      ),
      AgentStep(
        AgentAction.typeText,
        'Message likha jayega: $message',
        text: message,
      ),
      const AgentStep(
        AgentAction.confirmGate,
        'Send se pehle aapse confirm',
        target: 'Send',
        needsConfirm: true,
      ),
      const AgentStep(
        AgentAction.readScreen,
        'Bheja ya nahi, screen padhkar verify',
      ),
    ]);
  }

  // Generic sequence: "Search dabao phir dawai likho"
  if (t.contains('dabao') || t.contains('tap')) {
    final steps = <AgentStep>[];
    for (final part in t.split(RegExp(r'\bphir\b|\bthen\b|\baur\b'))) {
      final p = part.trim();
      if (p.contains('likho') || p.contains('type')) {
        final text = _clean(p.replaceAll('likho', '').replaceAll('type', ''));
        steps.add(
          AgentStep(AgentAction.typeText, 'Likha jayega: $text', text: text),
        );
      } else if (p.contains('scroll')) {
        steps.add(const AgentStep(AgentAction.scroll, 'Neeche scroll'));
      } else if (p.contains('back') || p.contains('peeche')) {
        steps.add(const AgentStep(AgentAction.back, 'Back jayega'));
      } else {
        final target = _clean(
          p.replaceAll('dabao', '').replaceAll('tap karo', ''),
        );
        if (target.isNotEmpty) {
          steps.add(
            AgentStep(
              AgentAction.tapText,
              '"$target" tap hoga',
              target: target,
              needsConfirm: needsConfirmLabel(target),
            ),
          );
        }
      }
    }
    if (steps.isNotEmpty) return make('Phone control steps', steps);
  }

  // Search inside an app: "YouTube kholo aur bhajan search karo"
  final searchText =
      _after(t, ['search karo ', 'search me ', 'search ']) ??
      RegExp(r'(.+?)\s+search karo').firstMatch(t)?.group(1);
  if (t.contains('search')) {
    final app = t.contains('youtube')
        ? 'YouTube'
        : t.contains('google')
        ? 'Chrome'
        : t.contains('amazon')
        ? 'Amazon'
        : 'app';
    final query = _clean(
      searchText ?? '',
    ).replaceAll('youtube kholo aur', '').trim();
    return make('$app me search: $query', [
      AgentStep(AgentAction.openApp, '$app khulega', target: app),
      const AgentStep(AgentAction.wait, 'Screen load hone ka wait'),
      const AgentStep(
        AgentAction.tapText,
        'Search button tap',
        target: 'Search',
      ),
      AgentStep(
        AgentAction.typeText,
        'Search me likha jayega: $query',
        text: query,
      ),
      const AgentStep(AgentAction.readScreen, 'Results padhkar sunaye jayenge'),
    ]);
  }

  // Settings guidance: "Settings kholo aur Wi-Fi dabao"
  if (t.contains('settings')) {
    final target = _clean(_after(t, ['aur ', 'phir ']) ?? 'Settings');
    return make('Settings: $target', [
      const AgentStep(
        AgentAction.openApp,
        'Phone Settings khulegi',
        target: 'Settings',
      ),
      const AgentStep(AgentAction.wait, 'Screen load hone ka wait'),
      AgentStep(
        AgentAction.tapText,
        '$target par cursor jayega aur tap hoga',
        target: target.isEmpty ? 'Wi-Fi' : target,
      ),
      const AgentStep(
        AgentAction.readScreen,
        'Nayi screen padhkar sunayi jayegi',
      ),
    ]);
  }

  // Open app + read.
  final appName =
      _after(t, ['kholo ', 'open ']) ?? _clean(t.replaceAll('kholo', ''));
  if (t.contains('kholo') || t.contains('open')) {
    final name = appName.isEmpty ? 'app' : appName;
    return make('$name kholo', [
      AgentStep(AgentAction.openApp, '$name khulega', target: name),
      const AgentStep(AgentAction.wait, 'Screen load hone ka wait'),
      const AgentStep(AgentAction.readScreen, 'Screen padhkar sunayi jayegi'),
    ]);
  }

  return AgentPlan(
    goal: goal,
    title: 'Kaam samajh nahi aaya',
    steps: const [],
    safety: 'NEEDS_INFO',
    spoken:
        'Ye kaam samajh nahi aaya. Bolo: WhatsApp me Amma ko message karo, '
        'ya website kholo, ya Settings kholo.',
  );
}
