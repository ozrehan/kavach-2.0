import 'dart:async';

// material.dart is deprecated in Flutter 3.50 in favour of the
// material_ui package; kept until that package is stable for all targets.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../client.dart';
import '../services/accessibility_service.dart';
import '../services/command_parser.dart';
import '../services/cursor_service.dart';
import '../services/settings.dart';
import '../services/task_executor.dart';
import '../services/task_planner.dart';
import '../services/voice_service.dart';
import '../widgets/common.dart';

/// Kaam Karo / Do Task: say the work, Kavach 2.0 prepares it, the user
/// confirms with a big Yes, and the right app opens ready-filled.
/// Kavach 2.0 never taps inside other apps and never sends or pays itself.
class TaskPage extends StatefulWidget {
  final String? initialCommand;
  const TaskPage({super.key, this.initialCommand});

  @override
  State<TaskPage> createState() => _TaskPageState();
}

class _TaskPageState extends State<TaskPage> with WidgetsBindingObserver {
  final _controller = TextEditingController();
  TaskPlan? _plan;
  String _status = '';
  bool _busy = false;
  bool _accessibilityOn = false;
  bool _overlayOn = false;
  bool _cursorShowing = false;
  final _tapController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAccessibility();
    _checkOverlay();
    final initial = widget.initialCommand;
    if (initial != null && initial.trim().isNotEmpty) {
      _controller.text = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _prepare(initial);
      });
    }
  }

  Future<void> _checkAccessibility() async {
    final on = await accessibilityService.isEnabled();
    if (mounted) setState(() => _accessibilityOn = on);
  }

  Future<void> _checkOverlay() async {
    final on = await cursorService.canDrawOverlays();
    final showing = await cursorService.isShowing();
    if (mounted) {
      setState(() {
        _overlayOn = on;
        _cursorShowing = showing;
      });
    }
  }

  Future<void> _showCursorTest() async {
    if (!await cursorService.canDrawOverlays()) {
      if (mounted) {
        setState(
          () => _status =
              'Cursor permission OFF hai. Pehle Open Overlay '
              'Settings dabakar Kavach 2.0 ko Allow karo. Tap bina '
              'cursor ke bhi chalega.',
        );
      }
      await say(
        'Cursor permission nahi hai. Open Overlay Settings '
        'dabakar Kavach 2.0 ko Allow karo.',
      );
      return;
    }
    await say('Cursor dekho, chaaro corner jayega.');
    if (mounted) setState(() => _cursorShowing = true);
    final ok = await cursorService.demo();
    if (!mounted) return;
    setState(() {
      _cursorShowing = false;
      _status = ok
          ? 'Cursor test ho gaya.'
          : 'Cursor nahi chala. Permission check karo.';
    });
    await say(
      ok ? 'Cursor test ho gaya.' : 'Cursor nahi chala. Permission check karo.',
    );
  }

  Future<void> _hideCursor() async {
    await cursorService.hide();
    if (mounted) {
      setState(() {
        _cursorShowing = false;
        _status = 'Cursor band ho gaya.';
      });
    }
    await say('Cursor band ho gaya.');
  }

  @override
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from Android Settings: refresh both permission statuses.
    if (state == AppLifecycleState.resumed) {
      _checkAccessibility();
      _checkOverlay();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _tapController.dispose();
    super.dispose();
  }

  void _onTranscript(String text) {
    final command = parseCommand(text).command;
    if (command == KavachCommand.cursorOn) {
      _showCursorTest();
      return;
    }
    if (command == KavachCommand.cursorOff) {
      _hideCursor();
      return;
    }
    final t = text.trim().toLowerCase();
    final plan = _plan;
    if (plan != null && plan.isActionable) {
      if ([
        'haan',
        'ha',
        'yes',
        'kar do',
        'karo',
        'ok',
        'theek hai',
      ].any((w) => t == w || t.startsWith('$w '))) {
        _runConfirmed();
        return;
      }
      if ([
        'nahi',
        'no',
        'cancel',
        'mat karo',
        'vaddu',
      ].any((w) => t == w || t.startsWith('$w '))) {
        _cancel();
        return;
      }
    }
    _prepare(text);
  }

  void _prepare(String text) {
    final plan = parseTask(text, familyPhone: settings.familyPhone);
    // Dart backend planner records the task + safety verdict. Local
    // plan above is the fallback, so demo works if server is down.
    unawaited(() async {
      try {
        await client.raksha.planTask(text, settings.language);
      } catch (_) {
        // Local parser already handled it.
      }
    }());
    setState(() {
      _plan = plan;
      _status = '';
    });
    haptic();
    say(plan.isActionable ? plan.spokenConfirm : plan.detail);
  }

  Future<void> _runConfirmed() async {
    final plan = _plan;
    if (plan == null || !plan.isActionable || _busy) return;
    setState(() => _busy = true);
    final status = await executeTask(plan);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = status;
      _plan = null;
    });
    // The torch service already speaks its own result.
    if (plan.kind != TaskKind.torch) await say(status);
  }

  void _cancel() {
    setState(() {
      _plan = null;
      _status = 'Cancel ho gaya. Kuch nahi kiya.';
    });
    haptic();
    say('Cancel ho gaya. Kuch nahi kiya.');
  }

  IconData _iconFor(TaskKind kind) => switch (kind) {
    TaskKind.call => Icons.call,
    TaskKind.whatsapp => Icons.chat,
    TaskKind.sms => Icons.sms,
    TaskKind.email => Icons.email,
    TaskKind.volume => Icons.volume_up,
    TaskKind.maps => Icons.map,
    TaskKind.upi => Icons.currency_rupee,
    TaskKind.reminder => Icons.alarm_add,
    TaskKind.alarm => Icons.alarm,
    TaskKind.torch => Icons.flashlight_on,
    TaskKind.openApp => Icons.open_in_new,
    TaskKind.cancel => Icons.cancel,
    TaskKind.blocked => Icons.block,
    TaskKind.unknown => Icons.help_outline,
  };

  Widget _planCard(TaskPlan plan) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: KavachColors.mint, width: 2),
        boxShadow: KavachColors.softShadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(_iconFor(plan.kind), size: 40, color: KavachColors.teal),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  plan.title,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            plan.detail,
            style: TextStyle(fontSize: 20, height: settings.lineSpacing),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < plan.steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${i + 1}. ${plan.steps[i]}',
                style: const TextStyle(fontSize: 17),
              ),
            ),
          if (plan.isActionable) ...[
            const SizedBox(height: 14),
            Text(
              plan.confirmQuestion,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Haan, karo. Yes, do it.',
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: KavachColors.safe,
                        minimumSize: const Size.fromHeight(76),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                      onPressed: _busy ? null : _runConfirmed,
                      icon: const Icon(Icons.check_circle, size: 32),
                      label: const Text(
                        'Haan, karo',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: 'Nahi, cancel. No, cancel.',
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: KavachColors.danger,
                        minimumSize: const Size.fromHeight(76),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                      onPressed: _busy ? null : _cancel,
                      icon: const Icon(Icons.cancel, size: 32),
                      label: const Text(
                        'Nahi, cancel',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _accessibilityCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: KavachColors.teal, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.accessibility_new, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _accessibilityOn
                      ? 'Level 2 ON: screen padh sakta hai'
                      : 'Level 2: dusre app ki screen padhna',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Ye Android Accessibility permission se chalta hai. '
            'Settings mein Kavach 2.0 ON karne par hi Kavach 2.0 dusre app '
            'ki screen padhkar suna sakta hai, text par tap aur '
            'scroll kar sakta hai. Bina permission ke kuch nahi hota. '
            'PIN/OTP kabhi nahi dalta.',
            style: TextStyle(fontSize: 16, height: 1.35),
          ),
          const SizedBox(height: 12),
          if (!_accessibilityOn)
            BigButton(
              icon: Icons.settings_accessibility,
              label: 'Accessibility Settings kholo',
              sub: 'wahan Kavach 2.0 ON karo (phone par)',
              color: KavachColors.navy,
              onTap: () async {
                final ok = await accessibilityService.openSettings();
                if (!mounted) return;
                if (!ok) {
                  setState(
                    () => _status =
                        'Ye phone par khulega. Settings > Accessibility '
                        '> Kavach 2.0 ON karo.',
                  );
                  await say(
                    'Settings mein Accessibility mein Kavach 2.0 on karo.',
                  );
                }
              },
            )
          else ...[
            BigButton(
              icon: Icons.record_voice_over,
              label: 'Screen padhkar sunao',
              sub: 'jo screen par dikh raha hai',
              color: KavachColors.teal,
              onTap: () async {
                final text = await accessibilityService.readScreen();
                final shown = text.trim().isEmpty
                    ? 'Screen par padhne ko kuch nahi mila.'
                    : text.trim();
                if (mounted) setState(() => _status = shown);
                await say(shown);
              },
            ),
            const SizedBox(height: 10),
            BigButton(
              icon: Icons.swipe_down,
              label: 'Neeche scroll karo',
              sub: 'dusre app ki screen mein',
              color: KavachColors.navy,
              onTap: () async {
                final ok = await accessibilityService.scroll();
                await say(ok ? 'Scroll ho gaya.' : 'Scroll nahi hua.');
              },
            ),
          ],
          TextButton.icon(
            onPressed: _checkAccessibility,
            icon: const Icon(Icons.refresh),
            label: const Text('Permission check karo'),
          ),
        ],
      ),
    );
  }

  Widget _cursorCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: KavachColors.teal, width: 1.5),
        boxShadow: KavachColors.softShadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: KavachColors.mint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.mouse,
                  size: 30,
                  color: KavachColors.teal,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _overlayOn
                      ? 'Floating cursor ON hai'
                      : 'Floating cursor (dusre apps ke upar)',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: KavachColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _overlayOn
                ? 'Permission ON hai. Cursor screen par dikhega, '
                      'button tak smooth chalega, ring glow '
                      'karega, phir tap hoga.'
                : 'Permission OFF hai. "Display over other apps" '
                      'Allow karne par cursor dusre apps ke upar '
                      'dikhega. Bina permission ke tap chalega, '
                      'bas cursor nahi dikhega.',
            style: const TextStyle(fontSize: 16, height: 1.4),
          ),
          const SizedBox(height: 8),
          const Text(
            'Safety: PIN/OTP screen par cursor khud band ho jata '
            'hai aur Kavach 2.0 kabhi PIN nahi dalta. Kuch banking '
            'apps overlay ko block kar sakte hain; tab Hide '
            'Cursor dabakar cursor turant band kar do.',
            style: TextStyle(fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 14),
          const Text(
            'Cursor speed',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              for (final speed in cursorSpeeds)
                ButtonSegment(
                  value: speed,
                  label: Text(cursorSpeedLabel(speed)),
                ),
            ],
            selected: {settings.cursorSpeed},
            onSelectionChanged: (choice) =>
                settings.update(() => settings.cursorSpeed = choice.first),
          ),
          const SizedBox(height: 14),
          if (!_overlayOn)
            BigButton(
              icon: Icons.layers,
              label: 'Open Overlay Settings',
              sub: 'Display over other apps > Kavach 2.0 Allow',
              color: KavachColors.navy,
              onTap: () async {
                final ok = await cursorService.openOverlaySettings();
                if (!mounted) return;
                if (!ok) {
                  setState(
                    () => _status =
                        'Ye phone par khulega. Settings > Apps > '
                        'Kavach 2.0 > Display over other apps > Allow.',
                  );
                  await say(
                    'Settings mein Kavach 2.0 ko dusre apps ke upar '
                    'dikhne ki permission do.',
                  );
                }
              },
            ),
          if (!_overlayOn) const SizedBox(height: 10),
          BigButton(
            icon: Icons.mouse,
            label: 'Show Cursor Test',
            sub: 'cursor chaaro corner ghumega',
            color: KavachColors.teal,
            onTap: _showCursorTest,
          ),
          const SizedBox(height: 10),
          BigButton(
            icon: Icons.visibility_off,
            label: 'Hide Cursor',
            sub: _cursorShowing
                ? 'cursor abhi dikh raha hai, turant band karo'
                : 'cursor turant band karo (voice: cursor off)',
            color: KavachColors.danger,
            onTap: _hideCursor,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _tapController,
            style: const TextStyle(fontSize: 19),
            decoration: const InputDecoration(
              labelText: 'Cursor se tap karo (button ka naam)',
              hintText: 'Send, Search, Next...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          BigButton(
            icon: Icons.touch_app,
            label: 'Cursor Se Tap Karo',
            sub: 'pehle cursor jayega, phir tap hoga',
            color: KavachColors.navy2,
            onTap: () async {
              final status = await cursorService.tapTextWithCursor(
                _tapController.text,
              );
              if (mounted) setState(() => _status = status);
            },
          ),
          TextButton.icon(
            onPressed: () {
              _checkOverlay();
              _checkAccessibility();
            },
            icon: const Icon(Icons.refresh),
            label: const Text('Permission check karo'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return PageScaffold(
      title: 'Kaam Karo / Do Task',
      helpText:
          'Bolo kya kaam karna hai: Amma ko WhatsApp karo, station ka '
          'rasta dikhao, torch on karo. Main taiyaar karke poochunga, '
          'Haan dabane par hi app khulega.',
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Bolo, Kavach 2.0 kaam taiyaar karega.\n'
              'Say the task. Kavach 2.0 prepares it, you confirm.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            Center(child: MicButton(size: 150, onTranscript: _onTranscript)),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(
                hintText: 'Type karo: Amma ko WhatsApp karo...',
                border: OutlineInputBorder(),
              ),
              onSubmitted: _prepare,
            ),
            const SizedBox(height: 10),
            BigButton(
              icon: Icons.task_alt,
              label: 'Kaam Taiyaar Karo',
              sub: 'pehle confirm, phir app khulega',
              color: KavachColors.teal,
              onTap: () => _prepare(_controller.text),
            ),
            if (plan != null) ...[
              const SizedBox(height: 18),
              _planCard(plan),
            ],
            if (_status.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 20),
            const Text(
              'Try karo (demo, mic ke bina bhi chalega):',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final ex in taskExamples)
                  ActionChip(
                    avatar: const Icon(Icons.play_arrow, size: 18),
                    label: Text(ex, style: const TextStyle(fontSize: 16)),
                    onPressed: () {
                      _controller.text = ex;
                      _prepare(ex);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 18),
            _accessibilityCard(),
            const SizedBox(height: 16),
            _cursorCard(),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: KavachColors.mint.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 28),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sach ye hai: bina Accessibility permission ke Kavach 2.0 '
                      'dusre app ke andar tap nahi karta. App ready-filled khulta hai, final Send, '
                      'Call ya UPI PIN aap hi dabate hain. Isi liye ye '
                      'safe hai.',
                      style: TextStyle(fontSize: 16, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
