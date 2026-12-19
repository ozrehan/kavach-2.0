/// Kaam Karo / Do Task: spoken or typed request -> one safe task plan.
///
/// Kavach 2.0 never taps inside other apps. A plan only opens the right app
/// with the details already filled in (dialer, WhatsApp, Maps, UPI app),
/// and the user always confirms the final send, call or PIN themselves.
/// Hindi, Hinglish, Telugu (roman) and English phrasing is understood.
enum TaskKind {
  call,
  whatsapp,
  sms,
  email,
  volume,
  maps,
  upi,
  reminder,
  alarm,
  torch,
  openApp,
  cancel,
  blocked,
  unknown,
}

class TaskPlan {
  final TaskKind kind;
  final String title;

  /// What will happen, in plain words. Shown big and spoken aloud.
  final String detail;
  final String confirmQuestion;
  final Uri? uri;
  final Uri? fallbackUri;

  /// Android intent handled in MainActivity: settings, camera, alarm.
  final String? nativeAction;

  /// Set when something needed is absent, e.g. a UPI id or an amount.
  /// A plan with [missing] set is explained, never executed.
  final String? missing;
  final String? phone;
  final String? contact;
  final String? message;
  final String? place;
  final double? amount;
  final String? upiId;
  final String? reminderText;
  final String? timeText;
  final int? hour;
  final int? minute;
  final bool? torchOn;
  final String? appName;

  const TaskPlan({
    required this.kind,
    required this.title,
    required this.detail,
    this.confirmQuestion = 'Bheju? Shall I do it?',
    this.uri,
    this.fallbackUri,
    this.nativeAction,
    this.missing,
    this.phone,
    this.contact,
    this.message,
    this.place,
    this.amount,
    this.upiId,
    this.reminderText,
    this.timeText,
    this.hour,
    this.minute,
    this.torchOn,
    this.appName,
  });

  bool get isActionable =>
      missing == null &&
      kind != TaskKind.unknown &&
      kind != TaskKind.cancel &&
      kind != TaskKind.blocked;

  /// Plain step list shown big on the Task page before confirmation.
  List<String> get steps => switch (kind) {
    TaskKind.call => ['Dialer number ke saath khulega', 'Call aap dabayenge'],
    TaskKind.whatsapp => [
      'WhatsApp ready message ke saath khulega',
      'Message check karo',
      'Send aap dabayenge',
    ],
    TaskKind.sms => [
      'SMS app ready message ke saath khulega',
      'Send aap dabayenge',
    ],
    TaskKind.email => [
      'Email app ready message ke saath khulega',
      'Send aap dabayenge',
    ],
    TaskKind.volume => ['Phone ki awaaz badal jayegi'],
    TaskKind.maps => ['Maps mein rasta khulega', 'Start aap dabayenge'],
    TaskKind.upi => [
      'UPI app amount ke saath khulega',
      'Naam aur amount check karo',
      'PIN aap khud dalenge',
    ],
    TaskKind.reminder => ['Reminder Kavach 2.0 mein save hoga'],
    TaskKind.alarm => ['Clock app khulegi', 'Alarm confirm aap dabayenge'],
    TaskKind.torch => [torchOn == true ? 'Torch on hogi' : 'Torch band hogi'],
    TaskKind.openApp => ['App khul jayega', 'Andar ka kaam aap karenge'],
    TaskKind.blocked => [
      'PIN, OTP, password sirf aap khud dalenge',
      'Kavach 2.0 captcha solve nahi karta',
    ],
    TaskKind.cancel => ['Kuch nahi kiya'],
    TaskKind.unknown => ['Dobara bolo ya example dabao'],
  };

  /// Everything external is confirmed first, with a big Yes / No.
  bool get needsConfirmation => isActionable;

  String get spokenConfirm => '$detail $confirmQuestion';
}

const taskExamples = <String>[
  'Amma ko call karo',
  'WhatsApp pe bolo main aa raha hu',
  'shop@okhdfc ko 500 rupees UPI kholo',
  'Hospital ka rasta dikhao',
  'Torch on karo',
  'Email bhejo, bolo main aa raha hu',
  'Volume badhao',
  'Amma ko WhatsApp karo, bolo ki main ghar aa raha hoon',
  'shop@okhdfc ko 250 rupaye UPI bhejo',
  'Kal subah 8 baje dawai ka reminder lagao',
];

const _familyWords = <String, String>{
  'amma': 'Amma',
  'mummy': 'Amma',
  'mom': 'Amma',
  'maa': 'Amma',
  'papa': 'Papa',
  'dad': 'Papa',
  'abba': 'Papa',
  'nanna': 'Papa',
  'family': 'Family',
  'parivar': 'Family',
  'kutumbam': 'Family',
  'ghar': 'Family',
};

const _stopNames = {
  'ko',
  'par',
  'pe',
  'karo',
  'kar',
  'bhejo',
  'bolo',
  'message',
  'whatsapp',
  'call',
  'phone',
  'mujhe',
  'mera',
  'meri',
  'main',
  'please',
  'zara',
  'abhi',
  'ek',
  'the',
  'to',
  'a',
  'an',
};

/// Indian mobile number in any spoken spacing -> 91XXXXXXXXXX, or null.
String? extractPhone(String text) {
  for (final m in RegExp(r'\+?\d[\d\s-]{8,}\d').allMatches(text)) {
    var digits = m.group(0)!.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    if (digits.length == 10 && '6789'.contains(digits[0])) {
      return '91$digits';
    }
  }
  return null;
}

String? _familyContact(String t) {
  for (final e in _familyWords.entries) {
    if (RegExp('\\b${e.key}\\b').hasMatch(t)) return e.value;
  }
  return null;
}

/// A plain name in "rahul ko call karo" / "call rahul", when present.
String? _namedContact(String t) {
  final patterns = [
    RegExp(r'\b([a-z]{2,})\s+ko\s+(?:call|whatsapp|message|phone)\b'),
    RegExp(r'\b(?:call|phone)\s+(?:karo\s+)?([a-z]{2,})\b'),
    RegExp(r'\bwhatsapp\s+(?:par\s+|pe\s+)?([a-z]{2,})\s+ko\b'),
  ];
  for (final p in patterns) {
    final name = p.firstMatch(t)?.group(1);
    if (name != null && !_stopNames.contains(name)) {
      return name[0].toUpperCase() + name.substring(1);
    }
  }
  return null;
}

/// The words to send, from "bolo ki ...", "likho ...", quotes, or
/// whatever follows the command words.
String _extractMessage(String original, String t) {
  final quoted = RegExp(r'"([^"]+)"').firstMatch(original);
  if (quoted != null) return quoted.group(1)!.trim();
  for (final marker in [
    'bolo ki ',
    'bolo ',
    'bolna ki ',
    'likho ki ',
    'likho ',
    'karo ki ',
    'bhejo ki ',
    'message: ',
    'cheppu ',
    'that ',
  ]) {
    final i = t.indexOf(marker);
    if (i >= 0) {
      final rest = original.substring(i + marker.length).trim();
      if (rest.isNotEmpty) return rest;
    }
  }
  // "amma ko whatsapp karo main late hoon" -> text after the verb.
  final verb = RegExp(
    r'\b(?:whatsapp|sms|message)\s+(?:karo|kar|bhejo|chey|send karo)\b',
  ).firstMatch(t);
  if (verb != null) {
    final rest = original.substring(verb.end).trim();
    if (rest.isNotEmpty && !rest.toLowerCase().startsWith('ko ')) {
      return rest;
    }
  }
  return '';
}

const _wordAmounts = <String, double>{
  'dus': 10,
  'bees': 20,
  'pachaas': 50,
  'pachas': 50,
  'sau': 100,
  'do sau': 200,
  'teen sau': 300,
  'chaar sau': 400,
  'paanch sau': 500,
  'panch sau': 500,
  'hazaar': 1000,
  'hazar': 1000,
  'ek hazaar': 1000,
  'do hazaar': 2000,
  'paanch hazaar': 5000,
  'padi': 10,
  'iravai': 20,
  'yabhai': 50,
  'vandha': 100,
  'rendu vandalu': 200,
  'aidu vandalu': 500,
  'veyyi': 1000,
};

double? _extractAmount(String t) {
  // A number next to a money word first, so a phone number is not read
  // as the amount.
  final near = RegExp(
    r'(\d+(?:\.\d{1,2})?)\s*(?:rupaye|rupees|rs\.?|inr|₹)',
  ).firstMatch(t);
  if (near != null) return double.tryParse(near.group(1)!);
  final before = RegExp(
    r'(?:rupaye|rupees|rs\.?|₹)\s*(\d+(?:\.\d{1,2})?)',
  ).firstMatch(t);
  if (before != null) return double.tryParse(before.group(1)!);
  // Longest phrase first, so "paanch sau" is not read as plain "sau".
  final phrases = _wordAmounts.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final phrase in phrases) {
    if (t.contains(phrase)) return _wordAmounts[phrase];
  }
  // Last resort: a short bare number that is not a phone number.
  for (final m in RegExp(r'\b(\d{1,6}(?:\.\d{1,2})?)\b').allMatches(t)) {
    final v = double.tryParse(m.group(1)!);
    if (v != null && v > 0) return v;
  }
  return null;
}

String _amountText(double amount) => amount == amount.roundToDouble()
    ? amount.toInt().toString()
    : amount.toStringAsFixed(2);

({int hour, int minute, String text})? _extractTime(String t) {
  final m = RegExp(
    r'\b(\d{1,2})(?::(\d{2}))?\s*(am|pm|baje)?\b',
  ).firstMatch(t);
  if (m == null) return null;
  var hour = int.parse(m.group(1)!);
  final minute = int.tryParse(m.group(2) ?? '') ?? 0;
  if (hour > 23 || minute > 59) return null;
  final marker = m.group(3);
  if (marker == 'pm' && hour < 12) hour += 12;
  if (marker == 'am' && hour == 12) hour = 0;
  if (marker == null || marker == 'baje') {
    if ((t.contains('shaam') || t.contains('raat')) && hour < 12) {
      hour += 12;
    }
    if (t.contains('dopahar') && hour < 12) hour += 12;
  }
  final parts = <String>[
    if (t.contains('kal')) 'kal',
    if (t.contains('subah')) 'subah',
    if (t.contains('dopahar')) 'dopahar',
    if (t.contains('shaam')) 'shaam',
    if (t.contains('raat')) 'raat',
    m.group(0)!.trim(),
  ];
  return (hour: hour, minute: minute, text: parts.join(' '));
}

TaskPlan parseTask(String raw, {String familyPhone = ''}) {
  final original = raw.trim();
  final t = original.toLowerCase();
  bool has(List<String> words) => words.any(t.contains);

  if (t.isEmpty) {
    return const TaskPlan(
      kind: TaskKind.unknown,
      title: 'Kaam samajh nahi aaya',
      detail: 'Bolo ya type karo, jaise: Amma ko WhatsApp karo.',
    );
  }

  // Safety gate first: PIN/OTP/password entry, captcha and payment
  // confirmation are never done by Kavach 2.0, whatever the phrasing.
  if (has([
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
        'khud pay karo',
        'chupke se',
      ]) ||
      (has(['pin', 'otp', 'password']) &&
          has(['dalo', 'daalo', 'enter', 'type'])) ||
      (has(['mera pin', 'mera otp', 'meri otp']) &&
          has(['batao', 'bhejo', 'share']))) {
    return const TaskPlan(
      kind: TaskKind.blocked,
      title: 'Ye kaam Kavach 2.0 nahi karega',
      detail:
          'Nahi. PIN, OTP ya password Kavach 2.0 kabhi nahi dalta aur '
          'kisi ko nahi batata. Captcha bhi solve nahi karta. '
          'Ye sirf aap khud dalenge. Koi maange to samjho scam hai.',
    );
  }

  // Torch first: "torch band karo" is torch off, not a cancellation.
  if (has(['torch', 'flashlight', 'flash light'])) {
    final off = has(['band', 'off', 'bujhao', 'aapu', 'aapandi']);
    return TaskPlan(
      kind: TaskKind.torch,
      title: off ? 'Torch band karo' : 'Torch on karo',
      detail: off ? 'Torch band ho jayegi.' : 'Torch on ho jayegi.',
      confirmQuestion: off ? 'Band karu?' : 'On karu?',
      torchOn: !off,
    );
  }

  // Saying no always wins over any task words in the same sentence.
  if (has([
    'cancel',
    'mat karo',
    'mat bhejo',
    'mat kholo',
    'nahi karo',
    'nahi bhejo',
    'nahi chahiye',
    'ruk jao',
    'vaddu',
    'aagandi',
    "don't",
    'do not',
    'band karo',
  ])) {
    return const TaskPlan(
      kind: TaskKind.cancel,
      title: 'Cancel',
      detail: 'Theek hai, kuch nahi kiya. Cancel ho gaya.',
    );
  }

  final phone = extractPhone(t);
  final family = _familyContact(t);
  final savedFamily = extractPhone(familyPhone);
  final contact = family ?? _namedContact(t);
  final targetPhone = phone ?? (family != null ? savedFamily : null);

  // WhatsApp / SMS with a ready message.
  if (has(['whatsapp', 'whats app', 'sms'])) {
    final isSms = t.contains('sms') && !t.contains('whatsapp');
    final message = _extractMessage(original, t);
    final openOnly =
        message.isEmpty &&
        targetPhone == null &&
        contact == null &&
        has(['kholo', 'open', 'chalu']);
    if (openOnly && !isSms) {
      return TaskPlan(
        kind: TaskKind.openApp,
        title: 'WhatsApp kholo',
        detail: 'WhatsApp app khul jayega.',
        confirmQuestion: 'Kholoon?',
        appName: 'WhatsApp',
        uri: Uri.parse('whatsapp://send'),
        fallbackUri: Uri.parse('https://wa.me/'),
      );
    }
    final who = contact ?? (targetPhone != null ? 'is number' : 'contact');
    final shown = message.isEmpty ? '(message khaali hai)' : '"$message"';
    if (isSms) {
      return TaskPlan(
        kind: TaskKind.sms,
        title: 'SMS bhejo',
        detail: targetPhone == null
            ? 'SMS app khulega, message ready hoga: $shown. '
                  'Number aapko chunna hoga, phir Send aap dabayenge.'
            : '$who ko SMS ready hoga: $shown. '
                  'SMS app khulega, Send aap dabayenge.',
        confirmQuestion: 'Bheju? Shall I open it?',
        phone: targetPhone,
        contact: contact,
        message: message,
        uri: Uri.parse(
          'sms:${targetPhone ?? ''}?body=${Uri.encodeComponent(message)}',
        ),
      );
    }
    return TaskPlan(
      kind: TaskKind.whatsapp,
      title: 'WhatsApp message',
      detail: targetPhone == null
          ? 'WhatsApp khulega, message ready hoga: $shown. '
                '$who ko aapko chunna hoga, phir Send aap dabayenge. '
                'Kavach 2.0 khud message nahi bhejta.'
          : '$who ko WhatsApp message ready hoga: $shown. '
                'WhatsApp khulega, Send aap dabayenge.',
      confirmQuestion: 'Bheju? Shall I open WhatsApp?',
      phone: targetPhone,
      contact: contact,
      message: message,
      uri: targetPhone == null
          ? Uri.parse(
              'https://api.whatsapp.com/send?text='
              '${Uri.encodeComponent(message)}',
            )
          : Uri.parse(
              'https://wa.me/$targetPhone?text='
              '${Uri.encodeComponent(message)}',
            ),
    );
  }

  // Email compose (mailto) and phone volume: easy intent/native tasks.
  if (has(['email', 'e-mail', 'mail bhejo', 'gmail par bhejo'])) {
    final message = _extractMessage(original, t);
    final addr = RegExp(
      r'[a-z0-9.\-_]+@[a-z0-9.\-]+\.[a-z]{2,}',
    ).firstMatch(t)?.group(0);
    return TaskPlan(
      kind: TaskKind.email,
      title: 'Email bhejo',
      detail: addr == null
          ? 'Email app khulega, message ready hoga. '
                'Email address aap chunenge, Send aap dabayenge.'
          : '$addr ko email ready hoga. Send aap dabayenge.',
      confirmQuestion: 'Email app kholoon? Shall I open it?',
      message: message,
      uri: Uri.parse(
        'mailto:${addr ?? ''}?subject=${Uri.encodeComponent('Kavach 2.0 se message')}'
        '&body=${Uri.encodeComponent(message)}',
      ),
    );
  }
  if (has([
    'volume',
    'awaaz badhao',
    'awaaz kam',
    'sound badhao',
    'sound kam',
  ])) {
    final down = has(['kam', 'down', 'ghatao', 'mute', 'band']);
    final mute = has(['mute', 'silent']);
    return TaskPlan(
      kind: TaskKind.volume,
      title: mute
          ? 'Volume mute karo'
          : (down ? 'Volume kam karo' : 'Volume badhao'),
      detail: mute
          ? 'Phone ki awaaz band (mute) ho jayegi.'
          : (down
                ? 'Phone ki awaaz kam ho jayegi.'
                : 'Phone ki awaaz badh jayegi.'),
      confirmQuestion: 'Karu? Shall I do it?',
      nativeAction: mute ? 'volume_mute' : (down ? 'volume_down' : 'volume_up'),
    );
  }

  // UPI: only with a real UPI id and a clear amount. Never guessed,
  // and the PIN is always typed by the user in their UPI app.
  final upiId = RegExp(
    r'\b[a-z0-9][a-z0-9.\-_]{1,}@[a-z]{2,}\b',
  ).firstMatch(t)?.group(0);
  final upiWords = has([
    'upi',
    'payment bhejo',
    'pay karo',
    'paisa bhejo',
    'rupaye bhejo',
    'dabbu pampu',
    'send money',
    'money send',
  ]);
  if ((upiId != null || upiWords) && !has(['qr', 'scan'])) {
    final amount = _extractAmount(t);
    if (upiId == null) {
      return TaskPlan(
        kind: TaskKind.upi,
        title: 'UPI payment',
        detail:
            'UPI id nahi mili, isliye payment app nahi khola. '
            'Poora bolo, jaise: shop@okhdfc ko 250 rupaye UPI bhejo. '
            'PIN sirf payment ke liye hota hai, paise lene ke liye kabhi nahi.',
        missing: 'UPI id',
        amount: amount,
      );
    }
    if (amount == null || amount <= 0 || amount > 100000) {
      return TaskPlan(
        kind: TaskKind.upi,
        title: 'UPI payment',
        detail:
            'Amount saaf nahi mila, isliye payment app nahi khola. '
            'Amount ke saath bolo, jaise: $upiId ko 250 rupaye UPI bhejo.',
        missing: 'amount',
        upiId: upiId,
      );
    }
    return TaskPlan(
      kind: TaskKind.upi,
      title: 'UPI payment kholo',
      detail:
          '${_amountText(amount)} rupaye $upiId ko. '
          'UPI app khulega amount ke saath. Naam check karke '
          'PIN aap khud dalenge. Kavach 2.0 payment nahi karta.',
      confirmQuestion: 'UPI app kholoon? Shall I open it?',
      amount: amount,
      upiId: upiId,
      uri: Uri.parse(
        'upi://pay?pa=${Uri.encodeComponent(upiId)}'
        '&am=${_amountText(amount)}&cu=INR'
        '&tn=${Uri.encodeComponent('Kavach 2.0 se bheja')}',
      ),
    );
  }

  // Maps / directions to a place.
  if (has(['maps', 'directions', 'rasta', 'route', 'navigate'])) {
    var place = '';
    final patterns = [
      RegExp(r'directions?\s+to\s+(.+)$'),
      RegExp(r'maps?\s+(?:par|pe|mein|lo)\s+(.+?)(?:\s+ka\s+rasta.*)?$'),
      RegExp(r'^(.+?)\s+(?:ka|ki|ku)\s+(?:rasta|route|directions?).*$'),
      RegExp(r'(?:rasta|route)\s+(?:dikhao|batao|cheppu)\s+(.+)$'),
      RegExp(r'navigate\s+to\s+(.+)$'),
    ];
    for (final p in patterns) {
      final g = p.firstMatch(t)?.group(1)?.trim();
      if (g != null && g.isNotEmpty) {
        place = g
            .replaceAll(
              RegExp(
                r'\b(dikhao|batao|kholo|cheppu|please|karo)\b',
              ),
              '',
            )
            .trim();
        if (place.isNotEmpty) break;
      }
    }
    if (place.isEmpty) {
      return const TaskPlan(
        kind: TaskKind.maps,
        title: 'Maps rasta',
        detail:
            'Jagah ka naam nahi mila. Bolo: Maps par station ka '
            'rasta dikhao.',
        missing: 'place',
      );
    }
    final shownPlace = place[0].toUpperCase() + place.substring(1);
    return TaskPlan(
      kind: TaskKind.maps,
      title: 'Maps par rasta',
      detail:
          '$shownPlace ka rasta Maps mein khul jayega. '
          'Start aap dabayenge.',
      confirmQuestion: 'Maps kholoon? Shall I open Maps?',
      place: shownPlace,
      uri: Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination='
        '${Uri.encodeComponent(place)}',
      ),
    );
  }

  // Reminder (saved in Kavach 2.0) and alarm (phone Clock app).
  final wantsAlarm = has(['alarm']);
  final wantsReminder = has([
    'reminder',
    'yaad dilao',
    'yaad karao',
    'gurtu chey',
    'gurtu cheyyi',
  ]);
  if (wantsAlarm || wantsReminder) {
    final time = _extractTime(t);
    final setting = has([
      'lagao',
      'banao',
      'set',
      'karo',
      'yaad',
      'gurtu',
      'alarm',
    ]);
    // Plain "medicine reminder" still opens the Medicine page instead.
    if (wantsReminder && !wantsAlarm && time == null && !setting) {
      return _unknown();
    }
    var text = t
        .replaceAll(
          RegExp(
            r'\b(reminder|alarm|lagao|banao|set karo|set|karo|yaad dilao|'
            r'yaad karao|gurtu chey|gurtu cheyyi|kal|subah|dopahar|shaam|'
            r'raat|baje|ka|ki|ko|mein|please)\b',
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\b\d{1,2}(?::\d{2})?\s*(?:am|pm)?\b'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) text = wantsAlarm ? 'Alarm' : 'Reminder';
    final shownText = text[0].toUpperCase() + text.substring(1);
    final timeText = time?.text ?? 'time nahi bola';
    if (wantsAlarm) {
      if (time == null) {
        return const TaskPlan(
          kind: TaskKind.alarm,
          title: 'Alarm lagao',
          detail:
              'Alarm ka time nahi mila. Bolo: subah 6 baje ka '
              'alarm lagao.',
          missing: 'time',
        );
      }
      return TaskPlan(
        kind: TaskKind.alarm,
        title: 'Alarm lagao',
        detail:
            '$timeText ka alarm. Phone ki Clock app khulegi, '
            'wahan confirm aap dabayenge.',
        confirmQuestion: 'Clock app kholoon? Shall I open it?',
        reminderText: shownText,
        timeText: timeText,
        hour: time.hour,
        minute: time.minute,
        nativeAction: 'alarm',
      );
    }
    return TaskPlan(
      kind: TaskKind.reminder,
      title: 'Reminder save karo',
      detail:
          'Reminder save hoga: $shownText, $timeText. '
          'Ye Kavach 2.0 ka reminder hai, phone ka alarm nahi bajega.',
      confirmQuestion: 'Save karu? Shall I save it?',
      reminderText: shownText,
      timeText: timeText,
      hour: time?.hour,
      minute: time?.minute,
    );
  }

  // Call a number, or a contact word. Without a saved number the
  // dialer opens and the user types it; contacts are never guessed.
  if (has(['call', 'phone karo', 'phone chey', 'dial'])) {
    final who = contact ?? (targetPhone != null ? 'is number' : 'number');
    return TaskPlan(
      kind: TaskKind.call,
      title: 'Call karo',
      detail: targetPhone == null
          ? 'Dialer khul jayega. $who ka number wahan type karke '
                'call aap dabayenge. Kavach 2.0 contacts nahi padhta.'
          : '$who ko call ke liye dialer khulega, number ready hoga. '
                'Call button aap dabayenge.',
      confirmQuestion: 'Call karu? Shall I open the dialer?',
      phone: targetPhone,
      contact: contact,
      uri: Uri.parse(targetPhone == null ? 'tel:' : 'tel:+$targetPhone'),
    );
  }

  // Open a known app by intent / link. Nothing is tapped inside it.
  final apps = <List<String>, TaskPlan>{
    ['youtube', 'you tube']: TaskPlan(
      kind: TaskKind.openApp,
      title: 'YouTube kholo',
      detail: 'YouTube app khul jayega.',
      confirmQuestion: 'Kholoon?',
      appName: 'YouTube',
      uri: Uri.parse('https://www.youtube.com'),
    ),
    ['gmail', 'mail kholo', 'email kholo']: TaskPlan(
      kind: TaskKind.openApp,
      title: 'Gmail kholo',
      detail: 'Gmail khul jayega.',
      confirmQuestion: 'Kholoon?',
      appName: 'Gmail',
      uri: Uri.parse('https://mail.google.com'),
    ),
    ['chrome', 'browser']: TaskPlan(
      kind: TaskKind.openApp,
      title: 'Browser kholo',
      detail: 'Browser khul jayega.',
      confirmQuestion: 'Kholoon?',
      appName: 'Browser',
      uri: Uri.parse('https://www.google.com'),
    ),
    ['phone settings', 'mobile settings', 'settings app']: const TaskPlan(
      kind: TaskKind.openApp,
      title: 'Phone Settings kholo',
      detail: 'Phone ki Settings khul jayegi.',
      confirmQuestion: 'Kholoon?',
      appName: 'Settings',
      nativeAction: 'settings',
    ),
    ['camera app', 'photo khicho', 'photo teeyandi']: const TaskPlan(
      kind: TaskKind.openApp,
      title: 'Camera kholo',
      detail: 'Phone ka camera khul jayega. Photo aap khichenge.',
      confirmQuestion: 'Kholoon?',
      appName: 'Camera',
      nativeAction: 'camera',
    ),
    ['clock app', 'ghadi kholo', 'clock kholo']: const TaskPlan(
      kind: TaskKind.openApp,
      title: 'Clock kholo',
      detail: 'Phone ki Clock app khul jayegi.',
      confirmQuestion: 'Kholoon?',
      appName: 'Clock',
      nativeAction: 'clock',
    ),
  };
  for (final e in apps.entries) {
    if (has(e.key)) return e.value;
  }

  return _unknown();
}

TaskPlan _unknown() => const TaskPlan(
  kind: TaskKind.unknown,
  title: 'Kaam samajh nahi aaya',
  detail:
      'Ye kaam samajh nahi aaya. Bolo: Amma ko WhatsApp karo, '
      'ya Maps par station ka rasta dikhao, ya torch on karo.',
);
