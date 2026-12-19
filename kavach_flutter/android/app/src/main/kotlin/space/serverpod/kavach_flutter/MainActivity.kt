package space.serverpod.kavach_flutter

import android.content.Context
import android.content.Intent
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioManager
import android.provider.AlarmClock
import android.provider.MediaStore
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kavach/torch")
            .setMethodCallHandler { call, result ->
                if (call.method != "setTorch") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val manager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
                    val cameraId = manager.cameraIdList.firstOrNull { id ->
                        manager.getCameraCharacteristics(id)
                            .get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
                    }
                    if (cameraId == null) {
                        result.success(false)
                    } else {
                        manager.setTorchMode(cameraId, call.argument<Boolean>("on") == true)
                        result.success(true)
                    }
                } catch (e: Exception) {
                    result.success(false)
                }
            }

        // Kaam Karo: open a system app with the work ready-filled.
        // The user confirms inside that app; Kavach 2.0 taps nothing there.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kavach/intents")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val intent = when (call.argument<String>("action")) {
                        "settings" -> Intent(Settings.ACTION_SETTINGS)
                        "camera" -> Intent(MediaStore.ACTION_IMAGE_CAPTURE)
                        "clock" -> Intent(AlarmClock.ACTION_SHOW_ALARMS)
                        "alarm" -> Intent(AlarmClock.ACTION_SET_ALARM).apply {
                            putExtra(
                                AlarmClock.EXTRA_HOUR,
                                call.argument<Int>("hour") ?: 7
                            )
                            putExtra(
                                AlarmClock.EXTRA_MINUTES,
                                call.argument<Int>("minute") ?: 0
                            )
                            putExtra(
                                AlarmClock.EXTRA_MESSAGE,
                                call.argument<String>("label") ?: "Kavach 2.0 alarm"
                            )
                            // Clock app shows the alarm; user confirms there.
                            putExtra(AlarmClock.EXTRA_SKIP_UI, false)
                        }
                        else -> null
                    }
                    val action = call.argument<String>("action")
                    if (action != null && action.startsWith("volume_")) {
                        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        when (action) {
                            "volume_up" -> audio.adjustStreamVolume(
                                AudioManager.STREAM_MUSIC,
                                AudioManager.ADJUST_RAISE,
                                AudioManager.FLAG_SHOW_UI
                            )
                            "volume_down" -> audio.adjustStreamVolume(
                                AudioManager.STREAM_MUSIC,
                                AudioManager.ADJUST_LOWER,
                                AudioManager.FLAG_SHOW_UI
                            )
                            else -> audio.adjustStreamVolume(
                                AudioManager.STREAM_MUSIC,
                                AudioManager.ADJUST_MUTE,
                                AudioManager.FLAG_SHOW_UI
                            )
                        }
                        result.success(true)
                    } else if (intent == null) {
                        result.success(false)
                    } else {
                        startActivity(intent)
                        result.success(true)
                    }
                } catch (e: Exception) {
                    result.success(false)
                }
            }

        // Level 2: Accessibility bridge. All actions fail soft when the
        // user has not enabled Kavach 2.0 in Accessibility Settings.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kavach/accessibility")
            .setMethodCallHandler { call, result ->
                try {
                    val service = KavachAccessibilityService.instance
                    when (call.method) {
                        "isEnabled" -> result.success(service != null)
                        "openSettings" -> {
                            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                            result.success(true)
                        }
                        "readScreen" -> result.success(service?.readScreenText() ?: "")
                        "tapText" -> result.success(
                            service?.tapByText(
                                call.argument<String>("text") ?: "",
                                call.argument<Boolean>("withCursor") ?: true
                            ) ?: false
                        )
                        "scroll" -> result.success(
                            service?.scrollForward(
                                call.argument<Boolean>("withCursor") ?: true
                            ) ?: false
                        )
                        "scrollUp" -> result.success(service?.scrollBackward() ?: false)
                        "readElements" ->
                            result.success(service?.readElements() ?: emptyList<Any>())
                        "typeText" -> result.success(
                            service?.typeText(call.argument<String>("text") ?: "")
                                ?: false
                        )
                        "back" -> result.success(service?.goBack() ?: false)
                        "home" -> result.success(service?.goHome() ?: false)
                        "openApp" -> result.success(
                            service?.openAppByName(call.argument<String>("name") ?: "")
                                ?: false
                        )
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    when (call.method) {
                        "readScreen" -> result.success("")
                        "readElements" -> result.success(emptyList<Any>())
                        else -> result.success(false)
                    }
                }
            }

        // Floating cursor: visual pointer over other apps. Real tap
        // still comes from Accessibility; cursor hides on PIN screens.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kavach/cursor")
            .setMethodCallHandler { call, result ->
                try {
                    val service = KavachAccessibilityService.instance
                    when (call.method) {
                        "canDrawOverlays" ->
                            result.success(KavachCursorOverlay.canDraw(this))
                        "openOverlaySettings" -> {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName")
                            )
                            startActivity(intent)
                            result.success(true)
                        }
                        "showCursor" ->
                            result.success(KavachCursorOverlay.show(this))
                        "hideCursor" -> {
                            KavachCursorOverlay.hide()
                            result.success(true)
                        }
                        "isShowingCursor" ->
                            result.success(KavachCursorOverlay.isShowing)
                        "isSecureScreen" ->
                            result.success(service?.isSecureScreen() ?: false)
                        "locateText" -> {
                            val point = service?.locateByText(
                                call.argument<String>("text") ?: ""
                            )
                            if (point == null) {
                                result.success(null)
                            } else {
                                result.success(
                                    mapOf("x" to point.first, "y" to point.second)
                                )
                            }
                        }
                        "moveCursor" -> {
                            val x = call.argument<Int>("x") ?: 0
                            val y = call.argument<Int>("y") ?: 0
                            val duration =
                                (call.argument<Int>("durationMs") ?: 800).toLong()
                            if (service?.isSecureScreen() == true) {
                                KavachCursorOverlay.hide()
                                result.success(false)
                            } else {
                                KavachCursorOverlay.moveTo(
                                    this, x, y, duration
                                ) { ok -> result.success(ok) }
                            }
                        }
                        "demoCursor" -> {
                            val duration =
                                (call.argument<Int>("durationMs") ?: 800).toLong()
                            KavachCursorOverlay.demoCorners(
                                this, duration
                            ) { ok -> result.success(ok) }
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    when (call.method) {
                        "locateText" -> result.success(null)
                        else -> result.success(false)
                    }
                }
            }
    }
}
