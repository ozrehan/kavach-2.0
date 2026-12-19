import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'voice_service.dart';

/// Phone flashlight via the Android torch channel in MainActivity.
/// Fails soft with a spoken reason on web / no-flash phones.
class TorchService {
  static const _channel = MethodChannel('kavach/torch');
  bool isOn = false;

  Future<void> toggle() => setOn(!isOn);

  /// Returns true when the torch really changed state.
  Future<bool> setOn(bool on) async {
    if (kIsWeb) {
      await say('Torch phone par chalegi.');
      return false;
    }
    try {
      final ok = await _channel.invokeMethod<bool>('setTorch', {'on': on});
      if (ok == true) {
        isOn = on;
        await say(isOn ? 'Torch on ho gayi.' : 'Torch band ho gayi.');
        return true;
      }
      await say('Is phone mein torch nahi mili.');
      return false;
    } catch (_) {
      await say('Torch nahi chali. Phone ki torch app use karo.');
      return false;
    }
  }
}

final torchService = TorchService();
