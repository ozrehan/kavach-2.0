// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../services/cursor_service.dart';
import '../services/settings.dart';
import '../services/voice_service.dart';
import '../widgets/api_keys_section.dart';
import '../widgets/common.dart';

/// Settings page: language, voice speed, font, contrast, toggles.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _phone = TextEditingController(text: settings.familyPhone);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => PageScaffold(
        title: 'Settings',
        helpText:
            'Yahan bhasha, awaaz ki speed, bada text, dark mode, '
            'shake SOS aur family number set karo.',
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ApiKeysSection(),
              const SizedBox(height: 24),
              const Text(
                'Bhasha / Language',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'hi-IN', label: Text('Hindi')),
                  ButtonSegment(value: 'te-IN', label: Text('Telugu')),
                  ButtonSegment(value: 'en-IN', label: Text('English')),
                ],
                selected: {settings.language},
                onSelectionChanged: (s) =>
                    settings.update(() => settings.language = s.first),
              ),
              const SizedBox(height: 20),
              Text(
                'Awaaz speed: ${settings.voiceSpeed.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 19),
              ),
              Slider(
                value: settings.voiceSpeed,
                min: 0.25,
                max: 0.8,
                divisions: 11,
                onChanged: (v) =>
                    settings.update(() => settings.voiceSpeed = v),
                onChangeEnd: (_) => say('Awaaz speed aisi rahegi.'),
              ),
              Text(
                'Text size: ${(settings.fontScale * 100).round()}%',
                style: const TextStyle(fontSize: 19),
              ),
              Slider(
                value: settings.fontScale,
                min: 0.8,
                max: 1.8,
                divisions: 10,
                onChanged: (v) => settings.update(() => settings.fontScale = v),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.contrast, size: 30),
                title: const Text(
                  'High contrast / dark mode',
                  style: TextStyle(fontSize: 19),
                ),
                value: settings.highContrast,
                onChanged: (v) =>
                    settings.update(() => settings.highContrast = v),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.vibration, size: 30),
                title: const Text(
                  'Vibration (haptics)',
                  style: TextStyle(fontSize: 19),
                ),
                value: settings.haptics,
                onChanged: (v) => settings.update(() => settings.haptics = v),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.phone_android, size: 30),
                title: const Text(
                  'Shake phone = SOS confirm',
                  style: TextStyle(fontSize: 19),
                ),
                subtitle: const Text(
                  'Confirm screen aayegi, cancel kar sakte ho',
                ),
                value: settings.shakeSos,
                onChanged: (v) => settings.update(() => settings.shakeSos = v),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.location_on, size: 30),
                title: const Text(
                  'SOS par location bhejo',
                  style: TextStyle(fontSize: 19),
                ),
                subtitle: const Text('Sirf SOS/fraud alert par, tracking nahi'),
                value: settings.shareLocation,
                onChanged: (v) =>
                    settings.update(() => settings.shareLocation = v),
              ),

              const SizedBox(height: 8),
              const Text(
                'Floating cursor speed',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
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
              SwitchListTile(
                secondary: const Icon(Icons.mouse, size: 30),
                title: const Text(
                  'Floating cursor dikhao',
                  style: TextStyle(fontSize: 19),
                ),
                subtitle: const Text(
                  'Tap se pehle cursor button tak jayega (phone permission chahiye)',
                ),
                value: settings.cursorEnabled,
                onChanged: (v) =>
                    settings.update(() => settings.cursorEnabled = v),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                style: const TextStyle(fontSize: 20),
                decoration: const InputDecoration(
                  labelText: 'Family phone number',
                  hintText: '9876543210',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              BigButton(
                icon: Icons.save,
                label: 'Number Save Karo',
                onTap: () async {
                  settings.update(
                    () => settings.familyPhone = _phone.text.trim(),
                  );
                  await say('Family number save ho gaya.');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
