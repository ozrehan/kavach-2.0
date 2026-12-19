/// Website control planner + JS builders (Flutter local fallback).
///
/// Kavach 2.0 controls websites inside the app WebView: open, read aloud,
/// click by text, type in search/fields, scroll, summarize.
/// Confirm before submit/purchase/login; never password/OTP/captcha.
enum WebsiteAction {
  open,
  readPage,
  clickText,
  typeSearch,
  scroll,
  back,
  forward,
  summarize,
  prices,
  blocked,
  unknown,
}

class WebsiteCommand {
  final WebsiteAction action;
  final String? url;
  final String? target;
  final String? text;
  final bool needsConfirm;
  final String spoken;
  const WebsiteCommand(
    this.action, {
    this.url,
    this.target,
    this.text,
    this.needsConfirm = false,
    required this.spoken,
  });
}

const websiteExamples = <String>[
  'Website kholo wikipedia.org',
  'Is page ko padho',
  'Login button dabao',
  'Search me dawai likho',
  'Page ka summary sunao',
  'Price batao',
];

String normalizeUrl(String raw) {
  var u = raw.trim().toLowerCase().replaceAll(' ', '');
  if (u.isEmpty) return 'https://wikipedia.org';
  if (!u.contains('.')) u = '$u.com';
  if (!u.startsWith('http://') && !u.startsWith('https://')) {
    u = 'https://$u';
  }
  return u;
}

bool _confirmWord(String t) => [
  'login',
  'sign in',
  'submit',
  'buy',
  'kharido',
  'order',
  'pay',
  'checkout',
  'book',
  'delete',
].any(t.contains);

WebsiteCommand parseWebsiteCommand(String raw) {
  final t = raw.trim().toLowerCase();
  if (t.isEmpty) {
    return const WebsiteCommand(
      WebsiteAction.unknown,
      spoken: 'Bolo: website kholo, ya is page ko padho.',
    );
  }
  if ((t.contains('password') || t.contains('otp') || t.contains('captcha')) &&
      (t.contains('dalo') ||
          t.contains('enter') ||
          t.contains('type') ||
          t.contains('solve'))) {
    return const WebsiteCommand(
      WebsiteAction.blocked,
      spoken:
          'Nahi. Password, OTP ya captcha Kavach 2.0 kabhi nahi dalta. '
          'Ye sirf aap khud karenge.',
    );
  }
  final urlMatch = RegExp(
    r'([a-z0-9-]+\.(?:com|org|in|net|gov\.in|co\.in)(?:/\S*)?)',
  ).firstMatch(t);
  if (t.contains('website kholo') ||
      t.contains('site kholo') ||
      t.contains('open ') ||
      urlMatch != null) {
    final url = normalizeUrl(urlMatch?.group(1) ?? 'wikipedia.org');
    return WebsiteCommand(
      WebsiteAction.open,
      url: url,
      spoken: 'Website khul rahi hai: $url',
    );
  }
  if (t.contains('summary') ||
      t.contains('saransh') ||
      t.contains('matlab batao')) {
    return const WebsiteCommand(
      WebsiteAction.summarize,
      spoken: 'Page ka summary sunata hu.',
    );
  }
  if (t.contains('price') || t.contains('daam') || t.contains('kimat')) {
    return const WebsiteCommand(
      WebsiteAction.prices,
      spoken: 'Page par price dhundhta hu.',
    );
  }
  if (t.contains('padho') || t.contains('read') || t.contains('sunao')) {
    return const WebsiteCommand(
      WebsiteAction.readPage,
      spoken: 'Page padhkar sunata hu.',
    );
  }
  if (t.contains('search') && (t.contains('likho') || t.contains('type'))) {
    var text = t
        .replaceAll(RegExp(r'search\s*(me|mein)?\s*'), '')
        .replaceAll('likho', '')
        .replaceAll('type karo', '')
        .trim();
    if (text.isEmpty) text = 'dawai';
    return WebsiteCommand(
      WebsiteAction.typeSearch,
      text: text,
      spoken: 'Search me "$text" likha jayega. Submit se pehle confirm.',
      needsConfirm: true,
    );
  }
  if (t.contains('dabao') || t.contains('click') || t.contains('tap')) {
    var target = t
        .replaceAll('button dabao', '')
        .replaceAll('dabao', '')
        .replaceAll('click karo', '')
        .replaceAll('click', '')
        .trim();
    if (target.isEmpty) target = 'next';
    final name = target[0].toUpperCase() + target.substring(1);
    return WebsiteCommand(
      WebsiteAction.clickText,
      target: name,
      needsConfirm: _confirmWord(t),
      spoken: _confirmWord(t)
          ? '"$name" dabane se pehle confirm karo. Haan bolo to dabau?'
          : '"$name" button dabata hu.',
    );
  }
  if (t.contains('scroll') || t.contains('neeche')) {
    return const WebsiteCommand(
      WebsiteAction.scroll,
      spoken: 'Page neeche scroll karta hu.',
    );
  }
  if (t.contains('back') || t.contains('peeche')) {
    return const WebsiteCommand(WebsiteAction.back, spoken: 'Peeche jata hu.');
  }
  if (t.contains('forward') || t.contains('aage')) {
    return const WebsiteCommand(
      WebsiteAction.forward,
      spoken: 'Aage jata hu.',
    );
  }
  return const WebsiteCommand(
    WebsiteAction.unknown,
    spoken:
        'Samajh nahi aaya. Bolo: is page ko padho, login button dabao, '
        'search me dawai likho.',
  );
}

/// JS: visible page text, trimmed for speech.
const jsReadPage = '''
(function(){
  var t = document.body ? document.body.innerText : '';
  return t.replace(/\\s+/g,' ').trim().substring(0, 3500);
})()
''';

/// JS: headings + first paragraphs for a spoken summary.
const jsSummary = '''
(function(){
  var parts = [];
  document.querySelectorAll('h1,h2').forEach(function(h){
    var s = h.innerText.trim(); if(s) parts.push(s);
  });
  document.querySelectorAll('p').forEach(function(p){
    var s = p.innerText.trim();
    if(s.length > 40 && parts.length < 8) parts.push(s);
  });
  return parts.join('. ').substring(0, 2500);
})()
''';

/// JS: prices found on the page.
const jsPrices = '''
(function(){
  var t = document.body ? document.body.innerText : '';
  var m = t.match(/(₹|Rs\\.?|INR)\\s?[\\d,]+(\\.\\d{1,2})?/g) || [];
  return Array.from(new Set(m)).slice(0, 12).join(', ');
})()
''';

String _jsEscape(String s) => s.replaceAll('\\', '\\\\').replaceAll("'", "\\'");

/// JS: click first link/button whose text contains [target].
/// Returns 'clicked:<label>' or 'notfound'.
String jsClickByText(String target) {
  final q = _jsEscape(target.toLowerCase());
  return '''
(function(){
  var q = '$q';
  var els = document.querySelectorAll('a,button,[role=button],input[type=submit],input[type=button]');
  for (var i = 0; i < els.length; i++) {
    var label = (els[i].innerText || els[i].value || els[i].getAttribute('aria-label') || '').trim();
    if (label.toLowerCase().indexOf(q) >= 0) {
      els[i].scrollIntoView({block:'center'});
      els[i].click();
      return 'clicked:' + label.substring(0, 80);
    }
  }
  return 'notfound';
})()
''';
}

/// JS: type into search/first text field (never password fields).
String jsTypeSearch(String text) {
  final v = _jsEscape(text);
  return '''
(function(){
  var fields = document.querySelectorAll(
    'input[type=search], input[name=q], input[name=query], input[type=text], textarea');
  for (var i = 0; i < fields.length; i++) {
    var f = fields[i];
    if (f.type === 'password' || f.disabled || f.readOnly) continue;
    f.focus();
    f.value = '$v';
    f.dispatchEvent(new Event('input', {bubbles:true}));
    f.dispatchEvent(new Event('change', {bubbles:true}));
    return 'typed';
  }
  return 'notfound';
})()
''';
}

const jsScroll = 'window.scrollBy(0, window.innerHeight * 0.8); "scrolled"';
