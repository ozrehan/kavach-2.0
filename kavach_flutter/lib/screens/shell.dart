import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
// material.dart is deprecated in Flutter 3.50 in favour of the
// material_ui package; kept until that package is stable for all targets.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../services/agent_planner.dart';
import '../services/command_parser.dart';
import '../services/cursor_service.dart';
import '../services/settings.dart';
import '../services/task_planner.dart';
import '../services/torch_service.dart';
import '../services/voice_service.dart';
import '../widgets/common.dart';
import 'agent_page.dart';
import 'list_screens.dart';
import 'pages.dart';
import 'settings_page.dart';
import 'task_page.dart';
import 'website_page.dart';

/// App shell: bottom navigation (Home, Scan, Voice, SOS, Family) plus
/// shake-to-SOS motion sensor and the voice-command executor that can
/// control every feature of the app.
class KavachShell extends StatefulWidget {
  const KavachShell({super.key});
  @override
  State<KavachShell> createState() => _KavachShellState();
}

class _KavachShellState extends State<KavachShell> {
  int _tab = 0;
  StreamSubscription<AccelerometerEvent>? _shakeSub;
  DateTime _lastShake = DateTime.fromMillisecondsSinceEpoch(0);
  bool _confirmingSos = false;

  @override
  void initState() {
    super.initState();
    _startShakeListener();
    settings.addListener(_startShakeListener);
  }

  @override
  void dispose() {
    settings.removeListener(_startShakeListener);
    _shakeSub?.cancel();
    super.dispose();
  }

  /// Motion sensor: hard shake -> SOS confirmation countdown with
  /// Cancel, so a false alarm never sends. No-op on web.
  void _startShakeListener() {
    _shakeSub?.cancel();
    if (kIsWeb || !settings.shakeSos) return;
    try {
      _shakeSub = accelerometerEventStream().listen((e) {
        final magnitude = sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
        final now = DateTime.now();
        if (magnitude > 28 &&
            now.difference(_lastShake) > const Duration(seconds: 4) &&
            !_confirmingSos) {
          _lastShake = now;
          _confirmShakeSos();
        }
      }, onError: (_) {});
    } catch (_) {
      // No accelerometer: shake SOS simply stays off.
    }
  }

  Future<void> _confirmShakeSos() async {
    _confirmingSos = true;
    await haptic(true);
    await say('Shake mila. SOS bhejun? Cancel karne ke liye button dabao.');
    if (!mounted) {
      _confirmingSos = false;
      return;
    }
    var seconds = 5;
    Timer? timer;
    final send = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            timer ??= Timer.periodic(const Duration(seconds: 1), (t) {
              seconds--;
              if (seconds <= 0) {
                t.cancel();
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext, true);
                }
              } else {
                setDialogState(() {});
              }
            });
            return AlertDialog(
              icon: const Icon(Icons.sos, size: 64, color: Colors.red),
              title: Text(
                'SOS bhejun? $seconds',
                style: const TextStyle(fontSize: 28),
              ),
              content: const Text(
                'Phone hila hai. Kuch na karo to SOS family ko jayega.',
                style: TextStyle(fontSize: 19),
              ),
              actions: [
                FilledButton.icon(
                  onPressed: () {
                    timer?.cancel();
                    Navigator.pop(dialogContext, false);
                  },
                  icon: const Icon(Icons.cancel),
                  label: const Text(
                    'Cancel, galti se hila',
                    style: TextStyle(fontSize: 19),
                  ),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                  ),
                  onPressed: () {
                    timer?.cancel();
                    Navigator.pop(dialogContext, true);
                  },
                  icon: const Icon(Icons.sos),
                  label: const Text(
                    'Haan, SOS bhejo',
                    style: TextStyle(fontSize: 19),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    timer?.cancel();
    _confirmingSos = false;
    if (send == true && mounted) {
      await sendSos(context);
    } else {
      await say('SOS cancel ho gaya. Sab theek hai.');
    }
  }

  void _push(Widget page) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  /// Voice control: every feature reachable by speaking/typing.
  /// Kaam Karo tasks (call, WhatsApp, Maps, UPI, torch...) go to the
  /// task page, which confirms before opening any other app.
  Future<void> executeCommand(String text) async {
    // Cursor on/off first: "cursor band karo" is not a task cancel.
    final early = parseCommand(text).command;
    if (early == KavachCommand.cursorOn || early == KavachCommand.cursorOff) {
      await _cursorVoice(early == KavachCommand.cursorOn);
      return;
    }
    // Total-control agent / website goals first.
    final lower = text.toLowerCase();
    if (lower.contains('website') ||
        RegExp(r'[a-z0-9-]+\.(com|org|in|net)').hasMatch(lower)) {
      _push(WebsitePage(initialUrl: parseAgentTask(text).steps.first.target));
      return;
    }
    if (lower.contains('agent') ||
        lower.contains('khud karo') ||
        (lower.contains('whatsapp') && lower.contains('message karo'))) {
      _push(AgentPage(initialCommand: text));
      return;
    }
    final task = parseTask(text, familyPhone: settings.familyPhone);
    if (task.kind != TaskKind.unknown) {
      _push(TaskPage(initialCommand: text));
      return;
    }
    final parsed = parseCommand(text);
    switch (parsed.command) {
      case KavachCommand.sos:
        await sendSos(context);
      case KavachCommand.callFamily:
        await say('Family ko call kar raha hoon.');
        await callFamily();
      case KavachCommand.scanMedicine:
        _push(const MedicinePage());
        await say('Medicine page khul gaya. Dawai scan karo.');
      case KavachCommand.scanQr:
        _push(const ScanPage(initialMode: 'qr'));
        await say('QR scan page khul gaya. Payment QR ki photo lo.');
      case KavachCommand.readCurrency:
        _push(const ScanPage(initialMode: 'currency'));
        await say('Currency page khul gaya. Note ki photo lo.');
      case KavachCommand.readSignboard:
        _push(const ScanPage(initialMode: 'signboard'));
        await say('Signboard page khul gaya. Board ki photo lo.');
      case KavachCommand.checkScam:
        setState(() => _tab = 1);
        await say('Scan page khul gaya. Message scan ya type karo.');
      case KavachCommand.repeat:
        await voiceService.repeatLast();
      case KavachCommand.slower:
        settings.update(
          () => settings.voiceSpeed = (settings.voiceSpeed - 0.08).clamp(
            0.25,
            0.8,
          ),
        );
        await say('Awaaz dheere kar di.');
      case KavachCommand.faster:
        settings.update(
          () => settings.voiceSpeed = (settings.voiceSpeed + 0.08).clamp(
            0.25,
            0.8,
          ),
        );
        await say('Awaaz tez kar di.');
      case KavachCommand.biggerText:
        settings.update(
          () => settings.fontScale = (settings.fontScale + 0.2).clamp(0.8, 1.8),
        );
        await say('Text bada kar diya.');
      case KavachCommand.smallerText:
        settings.update(
          () => settings.fontScale = (settings.fontScale - 0.2).clamp(0.8, 1.8),
        );
        await say('Text chhota kar diya.');
      case KavachCommand.langHindi:
        settings.update(() => settings.language = 'hi-IN');
        await say('Hindi bhasha on hai.');
      case KavachCommand.langTelugu:
        settings.update(() => settings.language = 'te-IN');
        await say('Telugu bhasha on hai.');
      case KavachCommand.langEnglish:
        settings.update(() => settings.language = 'en-IN');
        await say('English language is on.');
      case KavachCommand.openScan:
        setState(() => _tab = 1);
        await say('Scan page khul gaya.');
      case KavachCommand.openVoice:
        setState(() => _tab = 2);
        await say('Voice page khul gaya. Bolo kya karna hai.');
      case KavachCommand.openEasyRead:
        _push(const EasyReadPage());
        await say('Easy Read page khul gaya.');
      case KavachCommand.openMedicine:
        _push(const MedicinePage());
        await say('Medicine page khul gaya.');
      case KavachCommand.openFamily:
        setState(() => _tab = 4);
        await say('Family alerts khul gaye.');
      case KavachCommand.openHistory:
        _push(const HistoryScreen());
        await say('History khul gayi.');
      case KavachCommand.openSettings:
        _push(const SettingsPage());
        await say('Settings khul gayi.');
      case KavachCommand.openHome:
        Navigator.popUntil(context, (r) => r.isFirst);
        setState(() => _tab = 0);
        await say('Home page par aa gaye.');
      case KavachCommand.goBack:
        if (Navigator.canPop(context)) Navigator.pop(context);
      case KavachCommand.cursorOn:
        await _cursorVoice(true);
      case KavachCommand.cursorOff:
        await _cursorVoice(false);
      case KavachCommand.unknown:
        // Not a command: treat spoken text as a message to check.
        await runCheck(context, text, 'voice');
    }
  }

  /// Voice "cursor on/off": show the floating cursor (demo glide)
  /// or hide it instantly. Opens overlay settings if permission is
  /// missing, with spoken steps.
  Future<void> _cursorVoice(bool on) async {
    if (!on) {
      await cursorService.hide();
      await say('Cursor band ho gaya.');
      return;
    }
    if (!await cursorService.canDrawOverlays()) {
      await say(
        'Cursor ke liye Display over other apps permission chahiye. '
        'Settings khol raha hoon, wahan Kavach 2.0 ko Allow karo.',
      );
      await cursorService.openOverlaySettings();
      return;
    }
    await say('Cursor dekho, screen par ghumega.');
    await cursorService.demo();
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomePage(
        onCommand: executeCommand,
        goTab: (i) => setState(() => _tab = i),
        push: _push,
      ),
      const ScanPage(),
      VoicePage(onCommand: executeCommand),
      const SosPage(),
      const FamilyAlertsScreen(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          haptic();
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.camera_alt),
            label: 'Scan',
          ),
          NavigationDestination(icon: Icon(Icons.mic), label: 'Voice'),
          NavigationDestination(icon: Icon(Icons.sos), label: 'SOS'),
          NavigationDestination(
            icon: Icon(Icons.family_restroom),
            label: 'Family',
          ),
        ],
      ),
    );
  }
}

/// Home: premium hero, 3 mode cards, giant mic, family strip and the
/// full quick-action grid. Every existing action stays reachable here,
/// by voice, and from the bottom navigation.
class HomePage extends StatelessWidget {
  final void Function(String) onCommand;
  final void Function(int) goTab;
  final void Function(Widget) push;
  const HomePage({
    super.key,
    required this.onCommand,
    required this.goTab,
    required this.push,
  });

  bool get _easy => settings.mode == 'easy';
  bool get _contrast => settings.highContrast;

  TextStyle _title(double size, Color color) => TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w900,
    color: color,
    height: _easy ? 1.35 : 1.12,
    letterSpacing: _easy ? 0.8 : 0.1,
  );

  TextStyle _body(double size, Color color) => TextStyle(
    fontSize: size,
    color: color,
    height: _easy ? settings.lineSpacing : 1.3,
    letterSpacing: _easy ? 0.7 : 0,
    wordSpacing: _easy ? 2 : 0,
  );

  Widget _sectionTitle(String title, String sub) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 46,
            decoration: BoxDecoration(
              gradient: KavachColors.primaryGradient,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: _title(
                    24,
                    _contrast ? Colors.yellow : KavachColors.ink,
                  ),
                ),
                Text(
                  sub,
                  style: _body(
                    15,
                    _contrast ? Colors.white : KavachColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hero(BuildContext context) {
    return Semantics(
      label:
          'Kavach 2.0. Shield for blind, dyslexia and elder users. '
          'Point camera, ask by voice, hear the answer. No reading needed.',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(34),
          boxShadow: KavachColors.softShadow(KavachColors.navy),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(34),
          child: Stack(
            children: [
              const KavachImage(
                asset: 'assets/images/kavach_hero.webp',
                height: 292,
              ),
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xE60A1E3C),
                        Color(0x660A1E3C),
                        Color(0x000A1E3C),
                      ],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: KavachColors.heroGradient,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              'assets/images/kavach_logo.webp',
                              fit: BoxFit.cover,
                              semanticLabel: 'Kavach 2.0 logo',
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.shield,
                                size: 38,
                                color: KavachColors.teal,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'KAVACH 2.0',
                                style: _title(34, Colors.white).copyWith(
                                  letterSpacing: _easy ? 2.4 : 3,
                                ),
                              ),
                              Text(
                                'Team Pirates  •  Track 2',
                                style: _body(
                                  14,
                                  Colors.white.withValues(alpha: 0.88),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 34),
                    Text(
                      'No reading needed.',
                      style: _title(31, Colors.white),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Point camera. Ask by voice.\nHear the answer.',
                      style: _body(18, Colors.white),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _heroChip(Icons.visibility_off, 'Blind'),
                        _heroChip(Icons.menu_book, 'Dyslexia'),
                        _heroChip(Icons.elderly, 'Elder'),
                        _heroChip(Icons.record_voice_over, 'Hindi • Telugu'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heroChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.38)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: _body(13.5, Colors.white).copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeCard(String mode, IconData icon, String title, String sub) {
    final selected = settings.mode == mode;
    final fg = selected
        ? Colors.white
        : _contrast
        ? Colors.yellow
        : KavachColors.ink;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: '$title mode. $sub. ${selected ? 'Selected' : 'Tap to select'}',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(28),
            onTap: () {
              settings.update(() => settings.mode = mode);
              haptic();
              say('$title mode on hai.');
            },
            child: Ink(
              // Tall enough for a two-line title + two-line sub on a
              // narrow phone card without overflowing.
              height: 182,
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
              decoration: BoxDecoration(
                gradient: selected && !_contrast
                    ? KavachColors.primaryGradient
                    : null,
                color: selected
                    ? (_contrast ? Colors.black : null)
                    : _contrast
                    ? Colors.black
                    : _easy
                    ? KavachColors.cream
                    : Colors.white,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(
                  color: selected
                      ? (_contrast ? Colors.yellow : Colors.transparent)
                      : _contrast
                      ? Colors.yellow
                      : KavachColors.mint,
                  width: selected ? 2.5 : 1.2,
                ),
                boxShadow: KavachColors.softShadow(
                  selected ? KavachColors.teal : KavachColors.navy,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: selected
                              ? Colors.white.withValues(alpha: 0.18)
                              : KavachColors.mint,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          size: 32,
                          color: selected
                              ? Colors.white
                              : _contrast
                              ? Colors.yellow
                              : KavachColors.teal,
                        ),
                      ),
                      if (selected)
                        Positioned(
                          right: -5,
                          top: -5,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.check,
                              size: 17,
                              color: KavachColors.teal,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: _title(18, fg),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    sub,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: _body(
                      13,
                      selected
                          ? Colors.white.withValues(alpha: 0.9)
                          : _contrast
                          ? Colors.white
                          : KavachColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _familyStrip() {
    return Semantics(
      button: true,
      label: 'Family safety. Open family alerts. Call family button also here.',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: _contrast
              ? null
              : const LinearGradient(
                  colors: [Color(0xFFFFF1D6), Color(0xFFD9F2EC)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
          color: _contrast ? Colors.black : null,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: _contrast ? Colors.yellow : Colors.white,
            width: 1.4,
          ),
          boxShadow: KavachColors.softShadow(KavachColors.teal),
        ),
        child: Row(
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                gradient: KavachColors.primaryGradient,
                borderRadius: BorderRadius.circular(19),
              ),
              child: const Icon(
                Icons.family_restroom,
                size: 32,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => goTab(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Family safety on',
                        style: _title(
                          19,
                          _contrast ? Colors.yellow : KavachColors.ink,
                        ),
                      ),
                      Text(
                        'FRAUD / SOS alert family ko jayega',
                        style: _body(
                          14.5,
                          _contrast ? Colors.white : KavachColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: 'Call family',
              child: Material(
                color: KavachColors.safe,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: callFamily,
                  child: const SizedBox(
                    width: 58,
                    height: 58,
                    child: Icon(Icons.call, size: 30, color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _exampleChip(String text) {
    return Semantics(
      button: true,
      label: 'Try command: $text',
      child: Material(
        color: _contrast ? Colors.black : KavachColors.mint,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => onCommand(text),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: _contrast ? Colors.yellow : Colors.transparent,
              ),
            ),
            child: Text(
              text,
              style: _body(
                14.5,
                _contrast ? Colors.yellow : KavachColors.navy,
              ).copyWith(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ),
    );
  }

  Widget _micCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
      decoration: BoxDecoration(
        color: _contrast
            ? Colors.black
            : _easy
            ? KavachColors.cream
            : Colors.white,
        borderRadius: BorderRadius.circular(34),
        border: Border.all(
          color: _contrast ? Colors.yellow : KavachColors.mint,
          width: 1.4,
        ),
        boxShadow: KavachColors.softShadow(KavachColors.teal),
      ),
      child: Column(
        children: [
          Text(
            'Bolo, Kavach 2.0 karega',
            textAlign: TextAlign.center,
            style: _title(
              25,
              _contrast ? Colors.yellow : KavachColors.ink,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Bada mic dabao. Hindi, Telugu ya English bolo.',
            textAlign: TextAlign.center,
            style: _body(
              15.5,
              _contrast ? Colors.white : KavachColors.muted,
            ),
          ),
          const SizedBox(height: 18),
          MicButton(size: 188, onTranscript: onCommand),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 9,
            runSpacing: 9,
            children: [
              _exampleChip('dawai scan karo'),
              _exampleChip('Amma ko WhatsApp karo'),
              _exampleChip('torch on karo'),
              _exampleChip('SOS madad karo'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quickTile(
    IconData icon,
    String label,
    String sub,
    Color color,
    VoidCallback onTap,
  ) {
    final danger = label == 'SOS';
    return Semantics(
      button: true,
      label: '$label. $sub',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: () {
            haptic(danger);
            onTap();
          },
          child: Ink(
            padding: const EdgeInsets.fromLTRB(14, 16, 12, 14),
            decoration: BoxDecoration(
              gradient: danger && !_contrast
                  ? KavachColors.gradientFor(KavachColors.danger)
                  : null,
              color: danger
                  ? (_contrast ? Colors.black : null)
                  : _contrast
                  ? Colors.black
                  : _easy
                  ? KavachColors.cream
                  : Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: _contrast
                    ? Colors.yellow
                    : danger
                    ? Colors.transparent
                    : KavachColors.mint,
                width: _contrast ? 1.6 : 1.1,
              ),
              boxShadow: KavachColors.softShadow(
                danger ? KavachColors.danger : KavachColors.navy,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: danger ? null : KavachColors.gradientFor(color),
                    color: danger ? Colors.white.withValues(alpha: 0.2) : null,
                    borderRadius: BorderRadius.circular(19),
                    boxShadow: KavachColors.softShadow(color),
                  ),
                  child: Icon(icon, size: 31, color: Colors.white),
                ),
                const SizedBox(height: 12),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _title(
                    19,
                    danger && !_contrast
                        ? Colors.white
                        : _contrast
                        ? Colors.yellow
                        : KavachColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _body(
                    13.5,
                    danger && !_contrast
                        ? Colors.white.withValues(alpha: 0.92)
                        : _contrast
                        ? Colors.white
                        : KavachColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final actions = <(IconData, String, String, Color, VoidCallback)>[
      (
        Icons.camera_alt,
        'Scan',
        'medicine / notice',
        KavachColors.navy2,
        () => goTab(1),
      ),
      (
        Icons.mic,
        'Voice Control',
        'bolo, app chalega',
        KavachColors.teal,
        () => goTab(2),
      ),
      (
        Icons.shield,
        'Scam Check',
        'safe ya fraud',
        const Color(0xFF7C3AED),
        () => goTab(1),
      ),
      (
        Icons.sos,
        'SOS',
        'madad bulao',
        KavachColors.danger,
        () => goTab(3),
      ),
      (
        Icons.family_restroom,
        'Family',
        'alerts dekho',
        const Color(0xFF2563EB),
        () => goTab(4),
      ),
      (
        Icons.medication,
        'Medicine',
        'expiry + reminder',
        const Color(0xFF0891B2),
        () => push(const MedicinePage()),
      ),
      (
        Icons.menu_book,
        'Easy Read',
        'dyslexia ke liye',
        const Color(0xFFB45309),
        () => push(const EasyReadPage()),
      ),
      (
        Icons.history,
        'History',
        'purane scan',
        const Color(0xFF475569),
        () => push(const HistoryScreen()),
      ),
      (
        Icons.settings,
        'Settings',
        'bhasha, text, awaaz',
        const Color(0xFF334155),
        () => push(const SettingsPage()),
      ),
      (
        Icons.qr_code_scanner,
        'UPI QR Reader',
        'amount suno',
        const Color(0xFF047857),
        () => push(const ScanPage(initialMode: 'qr')),
      ),
      (
        Icons.currency_rupee,
        'Note Reader',
        'note kitna hai',
        const Color(0xFF65A30D),
        () => push(const ScanPage(initialMode: 'currency')),
      ),
      (
        Icons.signpost,
        'Board Reader',
        'bus / signboard',
        const Color(0xFF0F766E),
        () => push(const ScanPage(initialMode: 'signboard')),
      ),
      (
        Icons.flashlight_on,
        'Torch',
        'andhere ke liye',
        const Color(0xFF92400E),
        torchService.toggle,
      ),
      (
        Icons.call,
        'Call Family',
        'phone karo',
        Colors.green.shade700,
        callFamily,
      ),
      (
        Icons.task_alt,
        'Kaam Karo',
        'call, WhatsApp, Maps, UPI',
        const Color(0xFF0B8F8C),
        () => push(const TaskPage()),
      ),
      (
        Icons.smart_toy,
        'Agent Control',
        'phone khud chalaye, cursor ke saath',
        const Color(0xFF6D28D9),
        () => push(const AgentPage()),
      ),
      (
        Icons.language,
        'Website Control',
        'website padho, button dabao',
        const Color(0xFF0369A1),
        () => push(const WebsitePage()),
      ),
    ];

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => PageScaffold(
        title: 'Kavach 2.0',
        helpText:
            'Kavach 2.0 mein swagat hai. Bada mic dabao aur bolo. '
            'Ya neeche ke bade button dabao: Scan, Medicine, SOS, Family.',
        body: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                wide ? 28 : 16,
                16,
                wide ? 28 : 16,
                26,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _hero(context),
                      _sectionTitle(
                        'Apna mode chuno',
                        'Blind, dyslexia ya elder — Kavach 2.0 usi hisaab se chalega',
                      ),
                      // No CrossAxisAlignment.stretch here: this Row sits
                      // in a scroll view (unbounded height), and stretch
                      // forces infinite height, blanking the whole body.
                      // Mode cards already have a fixed height.
                      Row(
                        children: [
                          _modeCard(
                            'blind',
                            Icons.visibility_off,
                            'Blind',
                            'voice only',
                          ),
                          const SizedBox(width: 10),
                          _modeCard(
                            'easy',
                            Icons.menu_book,
                            'Easy Read',
                            'dyslexia',
                          ),
                          const SizedBox(width: 10),
                          _modeCard(
                            'elder',
                            Icons.elderly,
                            'Elder',
                            'Hindi/Telugu',
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _familyStrip(),
                      const SizedBox(height: 16),
                      _micCard(),
                      _sectionTitle(
                        'Sab kaam, ek jagah',
                        'Bade button dabao, ya mic se bolo',
                      ),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: actions.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: wide ? 4 : 2,
                          mainAxisSpacing: 13,
                          crossAxisSpacing: 13,
                          childAspectRatio: wide ? 0.94 : 0.9,
                        ),
                        itemBuilder: (context, i) {
                          final a = actions[i];
                          return _quickTile(a.$1, a.$2, a.$3, a.$4, a.$5);
                        },
                      ),
                      const SizedBox(height: 20),
                      Semantics(
                        label:
                            'Safety promise. Kavach 2.0 warns before payment. '
                            'It never enters PIN or OTP.',
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: _contrast ? Colors.black : KavachColors.navy,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: _contrast
                                  ? Colors.yellow
                                  : Colors.transparent,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.verified_user,
                                size: 36,
                                color: KavachColors.tealBright,
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Text(
                                  'Payment se pehle warning. '
                                  'PIN / OTP Kavach 2.0 kabhi nahi dalega.',
                                  style: _body(16, Colors.white).copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
