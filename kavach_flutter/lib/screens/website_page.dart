import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../client.dart';
import '../services/dyslexia_agent.dart';
import '../services/settings.dart';
import '../services/voice_service.dart';
import '../services/website_planner.dart';
import '../widgets/common.dart';
import '../widgets/easy_read_text.dart';

/// Website control inside the app: Kavach 2.0 opens the site in a WebView,
/// reads it aloud, clicks buttons by name, types in search, scrolls
/// and summarizes. Confirm before submit/purchase/login; password,
/// OTP and captcha are never entered. Web build opens external link.
class WebsitePage extends StatefulWidget {
  final String? initialUrl;
  const WebsitePage({super.key, this.initialUrl});
  @override
  State<WebsitePage> createState() => _WebsitePageState();
}

class _WebsitePageState extends State<WebsitePage> {
  final _urlController = TextEditingController(text: 'wikipedia.org');
  final _commandController = TextEditingController();
  WebViewController? _web;
  String _status = '';
  String _summary = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _web = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) {
              if (mounted) setState(() => _loading = true);
            },
            onPageFinished: (url) {
              if (mounted) {
                setState(() {
                  _loading = false;
                  _urlController.text = url;
                  _status = 'Page khul gaya. Bolo: is page ko padho.';
                });
              }
              say('Page khul gaya. Bolo, is page ko padho.');
            },
            onWebResourceError: (e) {
              if (mounted) {
                setState(
                  () => _status =
                      'Page nahi khula: ${e.description}. '
                      'Internet check karo ya dusri website bolo.',
                );
              }
            },
          ),
        );
    }
    final initial = widget.initialUrl;
    if (initial != null && initial.isNotEmpty) {
      _urlController.text = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) => _open(initial));
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _commandController.dispose();
    super.dispose();
  }

  Future<void> _open(String raw) async {
    final url = normalizeUrl(raw);
    setState(() => _status = 'Khul raha hai: $url');
    await say('Website khul rahi hai.');
    if (kIsWeb || _web == null) {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (mounted) {
        setState(
          () => _status = ok
              ? 'Web build me website bahar khuli hai: $url. '
                    'App ke andar control phone par chalega.'
              : 'Website nahi khuli. Link check karo.',
        );
      }
      return;
    }
    await _web!.loadRequest(Uri.parse(url));
  }

  Future<String> _js(String script) async {
    if (_web == null) return '';
    try {
      final result = await _web!.runJavaScriptReturningResult(script);
      return result.toString().replaceAll(RegExp(r'^"|"$'), '');
    } catch (_) {
      return '';
    }
  }

  Future<bool> _confirm(String label) async {
    await say('$label dabane se pehle confirm karo.');
    if (!mounted) return false;
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.warning_amber, size: 56, color: Colors.orange),
        title: Text('"$label" dabau?', style: const TextStyle(fontSize: 24)),
        content: const Text(
          'Ye login/submit/order jaisa step ho sakta hai. '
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
            label: const Text('Haan, dabao', style: TextStyle(fontSize: 20)),
          ),
        ],
      ),
    );
    return yes == true;
  }

  Future<void> _runCommand(String rawInput) async {
    final raw = correctSpelling(rawInput);
    if (wantsEasyHelp(rawInput)) {
      settings.update(() => settings.mode = 'easy');
    }
    if (wantsVoiceTyping(rawInput)) {
      await say('Keyboard nahi, mic se bolo. Main form me likh dunga.');
    }
    // 'Ye page asaan me padho' -> easy summary.
    final effective = raw.toLowerCase().contains('asaan')
        ? 'page summary sunao'
        : raw;
    final cmd = parseWebsiteCommand(effective);
    unawaited(() async {
      try {
        await client.raksha.planWebsiteTask(raw, settings.language);
      } catch (_) {
        // Local planner fallback.
      }
    }());
    setState(() => _status = cmd.spoken);
    await say(cmd.spoken);
    if (cmd.action == WebsiteAction.blocked ||
        cmd.action == WebsiteAction.unknown) {
      return;
    }
    if (cmd.action == WebsiteAction.open) {
      await _open(cmd.url ?? _urlController.text);
      return;
    }
    if (kIsWeb || _web == null) {
      const msg =
          'Web build me page ke andar control nahi hota. '
          'Phone app me Kavach 2.0 website ke andar button dabata hai.';
      if (mounted) setState(() => _status = msg);
      await say(msg);
      return;
    }
    switch (cmd.action) {
      case WebsiteAction.readPage:
        final text = await _js(jsReadPage);
        final shown = text.isEmpty
            ? 'Page par padhne ko kuch nahi mila.'
            : text;
        if (mounted) setState(() => _summary = shown);
        await say(shown);
      case WebsiteAction.summarize:
        final text = await _js(jsSummary);
        final shown = text.isEmpty ? 'Summary nahi mila.' : text;
        if (mounted) setState(() => _summary = shown);
        await say(shown);
      case WebsiteAction.prices:
        final text = await _js(jsPrices);
        final shown = text.isEmpty
            ? 'Is page par price nahi mila.'
            : 'Price mile: $text';
        if (mounted) setState(() => _summary = shown);
        await say(shown);
      case WebsiteAction.clickText:
        if (cmd.needsConfirm && !await _confirm(cmd.target ?? '')) {
          if (mounted) setState(() => _status = 'Cancel. Button nahi dabaya.');
          await say('Cancel ho gaya. Button nahi dabaya.');
          return;
        }
        final result = await _js(jsClickByText(cmd.target ?? ''));
        final msg = result.startsWith('clicked')
            ? '"${cmd.target}" dab gaya.'
            : '"${cmd.target}" is page par nahi mila. Naam check karo.';
        if (mounted) setState(() => _status = msg);
        await say(msg);
      case WebsiteAction.typeSearch:
        final result = await _js(jsTypeSearch(cmd.text ?? ''));
        final msg = result == 'typed'
            ? 'Search me "${cmd.text}" likh diya. Submit karna ho to bolo: search button dabao.'
            : 'Search box nahi mila is page par.';
        if (mounted) setState(() => _status = msg);
        await say(msg);
      case WebsiteAction.scroll:
        await _js(jsScroll);
        if (mounted) setState(() => _status = 'Page neeche scroll ho gaya.');
      case WebsiteAction.back:
        if (await _web!.canGoBack()) await _web!.goBack();
      case WebsiteAction.forward:
        if (await _web!.canGoForward()) await _web!.goForward();
      case WebsiteAction.open:
      case WebsiteAction.blocked:
      case WebsiteAction.unknown:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Website Control',
      helpText:
          'Website app ke andar khulegi. Bolo: is page ko padho, login '
          'button dabao, search me dawai likho, summary sunao. '
          'Password/OTP Kavach 2.0 kabhi nahi dalta.',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _urlController,
                        style: const TextStyle(fontSize: 19),
                        decoration: const InputDecoration(
                          labelText: 'Website',
                          hintText: 'wikipedia.org',
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: _open,
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: KavachColors.teal,
                        minimumSize: const Size(130, 64),
                      ),
                      onPressed: () => _open(_urlController.text),
                      icon: const Icon(Icons.language, size: 28),
                      label: const Text(
                        'Kholo',
                        style: TextStyle(fontSize: 20),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commandController,
                        style: const TextStyle(fontSize: 19),
                        decoration: const InputDecoration(
                          hintText: 'Bolo/type: is page ko padho...',
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: _runCommand,
                      ),
                    ),
                    const SizedBox(width: 10),
                    MicButton(
                      size: 72,
                      onTranscript: (text) {
                        _commandController.text = text;
                        _runCommand(text);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final ex in websiteExamples)
                      ActionChip(
                        label: Text(ex, style: const TextStyle(fontSize: 15)),
                        onPressed: () {
                          _commandController.text = ex;
                          _runCommand(ex);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final ex in dyslexiaExamples)
                      ActionChip(
                        avatar: const Icon(Icons.menu_book, size: 16),
                        label: Text(ex, style: const TextStyle(fontSize: 15)),
                        onPressed: () {
                          _commandController.text = ex;
                          _runCommand(ex);
                        },
                      ),
                  ],
                ),
                if (_loading) const LinearProgressIndicator(),
                if (_status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      _status,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (_summary.isNotEmpty) ...[
                  EasyReadText(title: 'Asaan me page', text: _summary),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 12),
              ],
            ),
          ),
          Expanded(
            child: kIsWeb || _web == null
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Web build: website bahar khulegi.\n'
                        'Phone app me website yahin andar khulti hai aur '
                        'Kavach 2.0 button dabata, padhta aur search likhta hai.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 19, height: 1.4),
                      ),
                    ),
                  )
                : WebViewWidget(controller: _web!),
          ),
        ],
      ),
    );
  }
}
