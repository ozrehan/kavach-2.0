// Website task planner (Dart backend).
//
// Plans website control inside the app WebView: open, read, click by
// text, type search, summarize. Confirm before submit/purchase/
// login; password/OTP/captcha always blocked.
import 'task_planner.dart';

TaskPlanData planWebsiteCommand(String raw, {String language = 'hi'}) {
  final t = raw.trim().toLowerCase();
  TaskPlanData make(
    String action,
    String title,
    List<String> steps, {
    String safety = 'SAFE',
    String params = '',
  }) => TaskPlanData(
    action: action,
    title: title,
    steps: steps,
    safety: safety,
    spokenText: '$title. ${steps.join('. ')}',
    params: params,
  );

  if ((t.contains('password') || t.contains('otp') || t.contains('captcha')) &&
      (t.contains('dalo') ||
          t.contains('enter') ||
          t.contains('type') ||
          t.contains('solve'))) {
    return make('website_blocked', 'Ye kaam Kavach 2.0 nahi karega', const [
      'Password, OTP aur captcha sirf aap khud dalenge',
      'Koi maange to scam samjho',
    ], safety: 'BLOCKED');
  }
  final url = RegExp(
    r'([a-z0-9-]+\.(?:com|org|in|net|gov\.in|co\.in)(?:/\S*)?)',
  ).firstMatch(t)?.group(1);
  if (t.contains('website') || t.contains('site kholo') || url != null) {
    final site = url ?? 'wikipedia.org';
    return make('website_open', 'Website kholo: $site', [
      'Website app ke andar khulegi: $site',
      'Page padhkar sunaya jayega',
      'Bolo kaunsa button dabana hai',
    ], params: 'url=https://$site');
  }
  if (t.contains('summary') || t.contains('saransh')) {
    return make('website_summary', 'Page summary', const [
      'Headings aur main lines padhi jayengi',
      'Chhota summary sunaya jayega',
    ]);
  }
  if (t.contains('price') || t.contains('daam')) {
    return make('website_prices', 'Page par price', const [
      'Page me price dhundha jayega',
      'Mile hue price sunaye jayenge',
    ]);
  }
  if (t.contains('search') && (t.contains('likho') || t.contains('type'))) {
    return make('website_search', 'Website search', const [
      'Search box me text likha jayega',
      'Submit se pehle aapse confirm hoga',
    ], safety: 'NEEDS_CONFIRM');
  }
  if (t.contains('dabao') || t.contains('click')) {
    final risky = [
      'login',
      'submit',
      'buy',
      'order',
      'pay',
      'checkout',
      'delete',
    ].any(t.contains);
    return make(
      'website_click',
      'Website button dabao',
      [
        'Button naam se dhundha jayega',
        if (risky) 'Dabane se pehle aapse confirm hoga',
        'Nayi screen padhkar verify hoga',
      ],
      safety: risky ? 'NEEDS_CONFIRM' : 'SAFE',
    );
  }
  if (t.contains('padho') || t.contains('read') || t.contains('sunao')) {
    return make('website_read', 'Page padho', const [
      'Page ka text padhkar sunaya jayega',
    ]);
  }
  if (t.contains('scroll') || t.contains('neeche')) {
    return make('website_scroll', 'Page scroll', const [
      'Page neeche scroll hoga',
    ]);
  }
  return make('website_unknown', 'Website kaam samajh nahi aaya', const [
    'Bolo: website kholo wikipedia.org',
    'Ya: is page ko padho',
    'Ya: login button dabao',
  ], safety: 'NEEDS_INFO');
}
