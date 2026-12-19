/// Kaam Karo task planner (Dart backend).
///
/// Turns a spoken/typed request into a safe step plan. Kavach 2.0 only
/// prepares work and opens the right app ready-filled; it never enters
/// a PIN/OTP, solves a captcha, or confirms a payment. Those requests
/// are blocked here and in the app, so the demo can never do them.
class TaskPlanData {
  final String action;
  final String title;
  final List<String> steps;
  final String safety; // SAFE | NEEDS_INFO | BLOCKED
  final String spokenText;
  final String params;

  const TaskPlanData({
    required this.action,
    required this.title,
    required this.steps,
    required this.safety,
    required this.spokenText,
    this.params = '',
  });
}

const _blockedWords = [
  'pin dalo',
  'pin daalo',
  'pin enter',
  'enter pin',
  'otp dalo',
  'otp daalo',
  'otp enter',
  'enter otp',
  'otp batao',
  'captcha',
  'password dalo',
  'password enter',
  'enter password',
  'payment confirm karo',
  'confirm payment',
  'pay kar do khud',
  'khud pay karo',
  'secretly',
  'chupke se',
];

TaskPlanData planTaskCommand(String raw, {String language = 'hi'}) {
  final t = raw.trim().toLowerCase();
  bool has(List<String> words) => words.any(t.contains);

  if (t.isEmpty) {
    return const TaskPlanData(
      action: 'unknown',
      title: 'Kaam samajh nahi aaya',
      steps: ['Bolo ya type karo: Amma ko call karo'],
      safety: 'NEEDS_INFO',
      spokenText: 'Bolo kya kaam karna hai. Jaise, Amma ko call karo.',
    );
  }

  // Safety gate first: secrets and payment confirmation are never done.
  if (has(_blockedWords) ||
      (has(['pin', 'otp', 'password']) &&
          has(['dalo', 'daalo', 'enter', 'type'])) ||
      (has(['mera pin', 'mera otp', 'meri otp']) &&
          has(['batao', 'bhejo', 'share']))) {
    return const TaskPlanData(
      action: 'blocked',
      title: 'Ye kaam Kavach 2.0 nahi karega',
      steps: [
        'PIN, OTP aur password sirf aap khud dalenge',
        'Kavach 2.0 captcha bhi solve nahi karta',
        'Koi maange to samjho scam hai',
      ],
      safety: 'BLOCKED',
      spokenText:
          'Nahi. PIN, OTP ya password Kavach 2.0 kabhi nahi dalta aur '
          'kisi ko nahi batata. Ye sirf aap khud dalenge.',
    );
  }

  TaskPlanData plan(
    String action,
    String title,
    List<String> steps, {
    String params = '',
  }) => TaskPlanData(
    action: action,
    title: title,
    steps: steps,
    safety: 'SAFE',
    spokenText: '$title. ${steps.join('. ')}. Haan bolo to shuru karu?',
    params: params,
  );

  // Total-control agent: multi-step phone tasks. Executor loop in
  // app: perceive -> cursor -> tap -> verify, STOP anytime.
  if (has(['website', 'site kholo']) ||
      RegExp(r'[a-z0-9-]+\.(com|org|in|net)').hasMatch(t)) {
    return plan('website', 'Website control', [
      'Website app ke andar khulegi',
      'Page padhkar sunaya jayega',
      'Button naam bolne par Kavach 2.0 dabayega',
      'Login/submit se pehle confirm hoga',
    ]);
  }
  if (has(['whatsapp']) && has(['message karo', 'ko bolo', 'me ', 'mein '])) {
    return plan('agent_whatsapp', 'WhatsApp agent task', [
      'WhatsApp khulega',
      'Contact ki chat dhundhkar tap hoga',
      'Message likha jayega',
      'Send se pehle aapse confirm hoga',
      'Bheja ya nahi screen padhkar verify hoga',
    ]);
  }
  if (has(['search']) && has(['youtube', 'google', 'amazon', 'app'])) {
    return plan('agent_search', 'App me search', [
      'App khulega',
      'Search button tap hoga',
      'Search text likha jayega',
      'Results padhkar sunaye jayenge',
    ]);
  }
  if (has(['settings']) && has(['dabao', 'tap', 'wifi', 'wi-fi'])) {
    return plan('agent_settings', 'Settings agent task', [
      'Phone Settings khulegi',
      'Cursor target tak jayega aur tap hoga',
      'Nayi screen padhkar sunayi jayegi',
    ]);
  }
  if (has(['dabao', 'tap karo']) && has(['phir', 'then'])) {
    return plan('agent_steps', 'Phone control steps', [
      'Har step: screen padho, cursor chalao, tap karo, verify karo',
      'Send/call/pay/delete se pehle confirm hoga',
      'STOP dabane par agent turant rukega',
    ]);
  }

  if (has(['torch', 'flashlight', 'flash light'])) {
    final off = has(['band', 'off', 'bujhao', 'aapu']);
    return plan('torch', off ? 'Torch band karo' : 'Torch on karo', [
      off ? 'Phone ki torch band hogi' : 'Phone ki torch on hogi',
    ]);
  }
  if (has(['whatsapp', 'whats app'])) {
    return plan('whatsapp', 'WhatsApp message', [
      'WhatsApp ready message ke saath khulega',
      'Message check karo',
      'Send aap dabayenge',
    ]);
  }
  if (has(['upi', 'payment', 'paisa bhejo', 'dabbu pampu'])) {
    final upiId = RegExp(
      r'\b[a-z0-9][a-z0-9.\-_]{1,}@[a-z]{2,}\b',
    ).firstMatch(t)?.group(0);
    final amount = RegExp(
      r'(\d+(?:\.\d{1,2})?)\s*(?:rupaye|rupees|rs)',
    ).firstMatch(t)?.group(1);
    if (upiId == null || amount == null) {
      return TaskPlanData(
        action: 'upi',
        title: 'UPI ke liye jaankari kam hai',
        steps: const [
          'UPI id aur amount dono bolo',
          'Jaise: shop@okhdfc ko 250 rupaye UPI bhejo',
          'PIN sirf payment ke liye hota hai, paise lene ke liye nahi',
        ],
        safety: 'NEEDS_INFO',
        spokenText:
            'UPI id aur amount dono bolo. Bina iske payment app nahi khulega.',
        params: 'upiId=${upiId ?? ''};amount=${amount ?? ''}',
      );
    }
    return plan('upi', 'UPI app kholo', [
      '$amount rupaye $upiId ko',
      'UPI app amount ke saath khulega',
      'Naam check karke PIN aap khud dalenge',
    ], params: 'upiId=$upiId;amount=$amount');
  }
  if (has(['maps', 'rasta', 'directions', 'route', 'navigate'])) {
    return plan('maps', 'Maps par rasta', [
      'Maps mein rasta khul jayega',
      'Start aap dabayenge',
    ]);
  }
  if (has(['reminder', 'yaad dilao', 'gurtu chey', 'alarm'])) {
    return plan('reminder', 'Reminder / alarm', [
      'Reminder Kavach 2.0 mein save hoga ya Clock app khulegi',
      'Time check karke confirm aap dabayenge',
    ]);
  }
  if (has(['settings'])) {
    return plan('settings', 'Phone Settings kholo', [
      'Phone ki Settings khul jayegi',
    ]);
  }
  if (has(['call', 'phone karo', 'phone chey', 'dial'])) {
    return plan('call', 'Call karo', [
      'Dialer number ke saath khulega',
      'Call button aap dabayenge',
    ]);
  }
  if (has(['sms', 'message bhejo'])) {
    return plan('sms', 'SMS bhejo', [
      'SMS app ready message ke saath khulega',
      'Send aap dabayenge',
    ]);
  }
  return const TaskPlanData(
    action: 'unknown',
    title: 'Kaam samajh nahi aaya',
    steps: [
      'Bolo: Amma ko call karo',
      'Ya: hospital ka rasta dikhao',
      'Ya: torch on karo',
    ],
    safety: 'NEEDS_INFO',
    spokenText: 'Ye kaam samajh nahi aaya. Amma ko call karo, aise bolo.',
  );
}
