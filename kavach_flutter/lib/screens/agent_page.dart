import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../client.dart';
import '../services/accessibility_service.dart';
import '../services/agent_executor.dart';
import '../services/agent_planner.dart';
import '../services/api_keys.dart';
import '../services/cursor_service.dart';
import '../services/dyslexia_agent.dart';
import '../services/settings.dart';
import '../services/voice_service.dart';
import '../widgets/common.dart';
import '../widgets/easy_read_text.dart';
import 'website_page.dart';

/// Total-control agent: voice goal -> multi-step plan -> Kavach 2.0 runs
/// it on the phone itself (perceive, cursor, tap, verify), speaking
/// progress. STOP anytime. Confirm before send/call/pay/delete.
class AgentPage extends StatefulWidget {
  final String? initialCommand;
  const AgentPage({super.key, this.initialCommand});
  @override
  State<AgentPage> createState() => _AgentPageState();
}

class _AgentPageState extends State<AgentPage> {
  final _controller = TextEditingController();
  AgentPlan? _plan;
  List<AgentStepState> _states = const [];
  String _status = '';
  bool _running = false;
  bool _accessibilityOn = false;
  bool _overlayOn = false;
  int _easyStep = 0;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
    final initial = widget.initialCommand;
    if (initial != null && initial.trim().isNotEmpty) {
      _controller.text = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _prepare(initial);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _checkPermissions() async {
    final a = await accessibilityService.isEnabled();
    final o = await cursorService.canDrawOverlays();
    if (mounted) {
      setState(() {
        _accessibilityOn = a;
        _overlayOn = o;
      });
    }
  }

  void _onTranscript(String text) {
    if (isStopCommand(text)) {
      _stop();
      return;
    }
    _prepare(text);
  }

  void _prepare(String rawText) {
    // Dyslexia help: gentle spelling correction before planning.
    final text = correctSpelling(rawText);
    if (wantsVoiceTyping(rawText)) {
      say('Theek hai, keyboard nahi. Mic dabakar bolo, main likh dunga.');
    }
    if (wantsEasyHelp(rawText)) {
      settings.update(() => settings.mode = 'easy');
    }
    final plan = parseAgentTask(text);
    unawaited(() async {
      try {
        await client.raksha.planAgentTask(
          text,
          '',
          settings.language,
          appGeminiApiKey: apiKeys.orNull(ApiKeyKind.gemini),
        );
      } catch (_) {
        // Local planner is the fallback; demo never dies.
      }
    }());
    setState(() {
      _plan = plan;
      _states = List.filled(plan.steps.length, AgentStepState.pending);
      _status = '';
      _easyStep = 0;
    });
    haptic();
    say(plan.spoken);
    if (plan.steps.any((s) => s.action == AgentAction.openWebsite)) {
      final url = plan.steps
          .firstWhere((s) => s.action == AgentAction.openWebsite)
          .target;
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => WebsitePage(initialUrl: url),
        ),
      );
    }
  }

  Future<bool> _confirm(AgentStep step) async {
    await say('${step.label}. Haan dabao to aage badhu, nahi to ruk jaunga.');
    if (!mounted) return false;
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.warning_amber, size: 56, color: Colors.orange),
        title: Text(step.label, style: const TextStyle(fontSize: 24)),
        content: const Text(
          'Ye final step hai (send/call/pay/delete jaisa). '
          'Haan dabane par hi Kavach 2.0 aage badhega.',
          style: TextStyle(fontSize: 18),
        ),
        actions: [
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: KavachColors.danger),
            onPressed: () => Navigator.pop(dialogContext, false),
            icon: const Icon(Icons.cancel, size: 30),
            label: const Text('Nahi, ruko', style: TextStyle(fontSize: 20)),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: KavachColors.safe),
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.check_circle, size: 30),
            label: const Text('Haan, karo', style: TextStyle(fontSize: 20)),
          ),
        ],
      ),
    );
    return yes == true;
  }

  Future<void> _run() async {
    final plan = _plan;
    if (plan == null || !plan.isActionable || _running) return;
    setState(() {
      _running = true;
      _status = 'Agent chal raha hai. Rokna ho to STOP dabao.';
      _states = List.filled(plan.steps.length, AgentStepState.pending);
    });
    final result = await agentExecutor.run(
      plan,
      onProgress: (p) {
        if (!mounted) return;
        setState(() {
          final next = [..._states];
          if (p.index < next.length) next[p.index] = p.state;
          _states = next;
          _status = p.message;
        });
      },
      confirm: _confirm,
    );
    if (!mounted) return;
    setState(() {
      _running = false;
      _status = result;
    });
    unawaited(_checkPermissions());
  }

  void _stop() {
    agentExecutor.stop();
    cursorService.hide();
    setState(() {
      _running = false;
      _status = 'STOP. Agent ruk gaya, cursor band.';
    });
    haptic(true);
    say('Ruk gaya. Kuch aur nahi kiya.');
  }

  Widget _permissionCard() {
    Widget row(bool on, String label, String sub, VoidCallback open) {
      return Row(
        children: [
          Icon(
            on ? Icons.check_circle : Icons.cancel,
            size: 34,
            color: on ? KavachColors.safe : KavachColors.danger,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(sub, style: const TextStyle(fontSize: 15)),
              ],
            ),
          ),
          if (!on) FilledButton(onPressed: open, child: const Text('ON karo')),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: KavachColors.teal, width: 1.5),
        boxShadow: KavachColors.softShadow(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Phone control permission',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          row(
            _accessibilityOn,
            'Accessibility ${_accessibilityOn ? 'ON' : 'OFF'}',
            'Screen padhna, tap, type, scroll ke liye',
            () async {
              await accessibilityService.openSettings();
              unawaited(_checkPermissions());
            },
          ),
          const SizedBox(height: 12),
          row(
            _overlayOn,
            'Floating cursor ${_overlayOn ? 'ON' : 'OFF'}',
            'Display over other apps: cursor dikhega',
            () async {
              await cursorService.openOverlaySettings();
              unawaited(_checkPermissions());
            },
          ),
          TextButton.icon(
            onPressed: _checkPermissions,
            icon: const Icon(Icons.refresh),
            label: const Text('Permission check karo'),
          ),
        ],
      ),
    );
  }

  Widget _planCard(AgentPlan plan) {
    IconData iconFor(AgentStepState s) => switch (s) {
      AgentStepState.done => Icons.check_circle,
      AgentStepState.running => Icons.hourglass_top,
      AgentStepState.failed => Icons.error,
      AgentStepState.skipped => Icons.skip_next,
      AgentStepState.pending => Icons.radio_button_unchecked,
    };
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
          Text(
            plan.title,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            'Safety: ${plan.safety}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: KavachColors.teal,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < plan.steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    iconFor(
                      i < _states.length ? _states[i] : AgentStepState.pending,
                    ),
                    size: 28,
                    color: KavachColors.teal,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${i + 1}. ${plan.steps[i].label}',
                      style: const TextStyle(fontSize: 18, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          if (plan.isActionable && !_running) ...[
            const SizedBox(height: 10),
            BigButton(
              icon: Icons.smart_toy,
              label: 'Agent Chalao — khud kaam karega',
              sub: 'cursor chalega, step by step sunayega',
              color: KavachColors.teal,
              onTap: _run,
            ),
          ],
        ],
      ),
    );
  }

  Widget _dyslexiaCard(AgentPlan? plan) {
    final easy = settings.mode == 'easy';
    final chunks = plan == null
        ? const <List<String>>[]
        : chunkSteps([for (final step in plan.steps) step.label]);
    final stepIndex = chunks.isEmpty
        ? 0
        : _easyStep.clamp(0, chunks.length - 1);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: KavachColors.cream,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: KavachColors.teal, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.menu_book, size: 32, color: KavachColors.teal),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Dyslexia Easy Read',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
              ),
              Switch(
                value: easy,
                onChanged: (on) => settings.update(
                  () => settings.mode = on ? 'easy' : 'blind',
                ),
              ),
            ],
          ),
          const Text(
            'Cream page, bade akshar, zyada gap, chhoti lines. '
            'Keyboard ki jagah mic se bolo, main likh dunga. '
            'Spelling galat ho to main theek kar dunga.',
            style: TextStyle(fontSize: 16, height: 1.5, letterSpacing: 0.8),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ex in dyslexiaExamples)
                ActionChip(
                  label: Text(ex, style: const TextStyle(fontSize: 15)),
                  onPressed: () {
                    _controller.text = ex;
                    _prepare(ex);
                  },
                ),
            ],
          ),
          if (chunks.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Ek step ek baar: ${stepIndex + 1} / ${chunks.length}',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            EasyReadText(
              title: 'Step ${stepIndex + 1}',
              text: chunks[stepIndex].join(' '),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: stepIndex > 0
                        ? () => setState(() => _easyStep = stepIndex - 1)
                        : null,
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Pichla step'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: KavachColors.teal,
                      minimumSize: const Size.fromHeight(56),
                    ),
                    onPressed: stepIndex < chunks.length - 1
                        ? () {
                            setState(() => _easyStep = stepIndex + 1);
                            say(chunks[stepIndex + 1].join(' '));
                          }
                        : null,
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Agla step'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return PageScaffold(
      title: 'Agent — Total Control',
      helpText:
          'Bolo kya kaam karna hai. Kavach 2.0 plan banakar phone par khud '
          'steps karega: screen padhega, cursor chalega, tap karega, '
          'verify karega. Rokna ho to STOP dabao ya ruko bolo.',
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Bolo kaam, Kavach 2.0 khud karega.\n'
              'Say the task. Kavach 2.0 does it step by step.',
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
                hintText: 'Type karo: WhatsApp me Amma ko message karo...',
                border: OutlineInputBorder(),
              ),
              onSubmitted: _prepare,
            ),
            const SizedBox(height: 10),
            BigButton(
              icon: Icons.account_tree,
              label: 'Plan Banao',
              sub: 'steps dekho, phir Agent Chalao',
              color: KavachColors.navy2,
              onTap: () => _prepare(_controller.text),
            ),
            const SizedBox(height: 12),
            Semantics(
              button: true,
              label: 'STOP. Agent turant roko.',
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: KavachColors.danger,
                  minimumSize: const Size.fromHeight(84),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                onPressed: _stop,
                icon: const Icon(Icons.stop_circle, size: 40),
                label: const Text(
                  'STOP — Ruko',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
                ),
              ),
            ),
            if (_status.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (plan != null) ...[
              const SizedBox(height: 18),
              _planCard(plan),
            ],
            const SizedBox(height: 20),
            const Text(
              'Try karo:',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final ex in agentExamples)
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
            BigButton(
              icon: Icons.language,
              label: 'Website Control',
              sub: 'website app ke andar kholo, padho, button dabao',
              color: KavachColors.navy,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const WebsitePage()),
              ),
            ),
            const SizedBox(height: 16),
            _dyslexiaCard(plan),
            const SizedBox(height: 16),
            _permissionCard(),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: KavachColors.teal, width: 1.5),
              ),
              child: const Text(
                'Kavach 2.0 total task coverage:\n'
                'Call, WhatsApp, SMS, Email, Maps, UPI open, '
                'Alarm/Reminder, Torch, Volume, Settings, '
                'App open/search, Form fill, Website tasks, '
                'Scan/Read, SOS, Family alert.\n'
                'Har bahar ka kaam pehle Haan confirm, '
                'PIN/OTP hamesha block.',
                style: TextStyle(fontSize: 17, height: 1.4),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: KavachColors.mint.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'Safety sach: PIN/OTP/password/captcha Kavach 2.0 kabhi nahi '
                'dalta. Send/call/pay/delete se pehle Haan confirm hoga. '
                'STOP kabhi bhi dabao, agent turant rukega.',
                style: TextStyle(fontSize: 16, height: 1.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
