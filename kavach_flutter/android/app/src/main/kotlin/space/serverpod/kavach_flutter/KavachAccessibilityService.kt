package space.serverpod.kavach_flutter

import android.accessibilityservice.AccessibilityService
import android.graphics.Rect
import android.os.Bundle
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent
import android.content.Intent
import android.view.accessibility.AccessibilityNodeInfo

/**
 * Level 2 control for blind/elder users. Runs only after the user
 * turns Kavach ON in Android Accessibility Settings. Reads visible
 * screen text aloud (via Flutter TTS), taps an item by its text, and
 * scrolls. It never enters PIN/OTP/password and never acts secretly:
 * every action comes from an explicit Kavach button/voice command.
 *
 * Floating cursor: when the user also allowed "Display over other
 * apps", the cursor first glides to the tap target and pulses, then
 * the tap happens, so anyone watching sees exactly what Kavach taps.
 * Without that permission taps still work, just without a cursor.
 * On PIN/OTP/password screens the cursor hides and no tap happens.
 */
class KavachAccessibilityService : AccessibilityService() {
    companion object {
        var instance: KavachAccessibilityService? = null
    }

    private var lastSecureCheckMs = 0L

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // No event logging or tracking. Only job here: if a PIN/OTP/
        // password screen appears while the cursor is up, hide it.
        if (!KavachCursorOverlay.isShowing) return
        val now = SystemClock.uptimeMillis()
        if (now - lastSecureCheckMs < 500L) return
        lastSecureCheckMs = now
        if (isSecureScreen()) KavachCursorOverlay.hide()
    }

    override fun onInterrupt() {}

    override fun onDestroy() {
        KavachCursorOverlay.hide()
        if (instance == this) instance = null
        super.onDestroy()
    }

    fun readScreenText(): String {
        val root = rootInActiveWindow ?: return ""
        val out = StringBuilder()
        collectText(root, out, 0)
        return out.toString().trim().take(3000)
    }

    private fun collectText(node: AccessibilityNodeInfo, out: StringBuilder, depth: Int) {
        if (depth > 25 || out.length > 3000) return
        val text = node.text?.toString()?.trim()
        val desc = node.contentDescription?.toString()?.trim()
        val label = when {
            !text.isNullOrEmpty() -> text
            !desc.isNullOrEmpty() -> desc
            else -> null
        }
        if (label != null && !out.contains(label)) {
            if (out.isNotEmpty()) out.append(". ")
            out.append(label)
        }
        for (i in 0 until node.childCount) {
            node.getChild(i)?.let { collectText(it, out, depth + 1) }
        }
    }

    /**
     * True on PIN/OTP/password screens: a password field, or clear
     * "enter PIN/OTP/password" wording. Narrow on purpose so a scam
     * message merely mentioning OTP does not block normal use.
     */
    fun isSecureScreen(): Boolean {
        val root = rootInActiveWindow ?: return false
        return hasSecureNode(root, 0)
    }

    private fun hasSecureNode(node: AccessibilityNodeInfo, depth: Int): Boolean {
        if (depth > 25) return false
        if (node.isPassword) return true
        val label = ((node.text?.toString() ?: "") + " " +
            (node.contentDescription?.toString() ?: "")).lowercase()
        val securePhrases = listOf(
            "enter pin", "upi pin", "enter your pin", "pin dalo",
            "enter otp", "otp dalo", "enter password", "password dalo",
            "enter passcode", "mpin"
        )
        if (securePhrases.any { label.contains(it) }) return true
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            if (hasSecureNode(child, depth + 1)) return true
        }
        return false
    }

    /**
     * Screen-pixel centre of the tappable item whose text matches
     * [query], or null when it is not on this screen. Used to send
     * the floating cursor to the right place before tapping.
     */
    fun locateByText(query: String): Pair<Int, Int>? {
        val root = rootInActiveWindow ?: return null
        val matches = root.findAccessibilityNodeInfosByText(query)
        for (node in matches) {
            var current: AccessibilityNodeInfo? = node
            var hops = 0
            while (current != null && hops < 6) {
                if (current.isClickable) {
                    val bounds = Rect()
                    current.getBoundsInScreen(bounds)
                    if (!bounds.isEmpty) {
                        return Pair(bounds.centerX(), bounds.centerY())
                    }
                }
                current = current.parent
                hops++
            }
        }
        // Not clickable itself: still point at the matched text.
        for (node in matches) {
            val bounds = Rect()
            node.getBoundsInScreen(bounds)
            if (!bounds.isEmpty) {
                return Pair(bounds.centerX(), bounds.centerY())
            }
        }
        return null
    }

    /**
     * Tap the item whose text matches [query]. With [withCursor] and
     * overlay permission, the cursor glides to the item's centre and
     * pulses first, then the tap happens. Without permission (or
     * withCursor=false, when Dart already moved the cursor) the tap
     * happens immediately. Never taps on a PIN/OTP/password screen.
     * Returns true when the tap happened or is scheduled after the
     * cursor move.
     */
    fun tapByText(query: String, withCursor: Boolean = true): Boolean {
        if (isSecureScreen()) {
            KavachCursorOverlay.hide()
            return false
        }
        if (withCursor && KavachCursorOverlay.canDraw(this)) {
            val point = locateByText(query)
            if (point != null) {
                KavachCursorOverlay.moveTo(this, point.first, point.second, 650L) { ok ->
                    // ok=false means the glide was cancelled (Hide
                    // Cursor / secure screen): do not tap then.
                    // Fresh lookup in case the node went stale.
                    if (ok) tapByTextImmediate(query)
                }
                return true
            }
        }
        return tapByTextImmediate(query)
    }

    /** The tap itself, no cursor. */
    private fun tapByTextImmediate(query: String): Boolean {
        val root = rootInActiveWindow ?: return false
        val matches = root.findAccessibilityNodeInfosByText(query)
        for (node in matches) {
            var current: AccessibilityNodeInfo? = node
            var hops = 0
            while (current != null && hops < 6) {
                if (current.isClickable &&
                    current.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                ) {
                    return true
                }
                current = current.parent
                hops++
            }
        }
        return false
    }

    /**
     * Scroll forward. With overlay permission the cursor first
     * glides to the middle of the screen and pulses, then the
     * scroll happens. Without it, scrolls immediately.
     */
    fun scrollForward(withCursor: Boolean = true): Boolean {
        val root = rootInActiveWindow ?: return false
        val scrollable = findScrollable(root, 0) ?: return false
        if (withCursor && KavachCursorOverlay.canDraw(this)) {
            val metrics = resources.displayMetrics
            KavachCursorOverlay.moveTo(
                this,
                metrics.widthPixels / 2,
                (metrics.heightPixels * 0.6f).toInt(),
                650L
            ) { ok ->
                if (ok) {
                    scrollable.performAction(
                        AccessibilityNodeInfo.ACTION_SCROLL_FORWARD
                    )
                }
            }
            return true
        }
        return scrollable.performAction(
            AccessibilityNodeInfo.ACTION_SCROLL_FORWARD
        )
    }

    private fun findScrollable(
        node: AccessibilityNodeInfo,
        depth: Int
    ): AccessibilityNodeInfo? {
        if (depth > 25) return null
        if (node.isScrollable) return node
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            val found = findScrollable(child, depth + 1)
            if (found != null) return found
        }
        return null
    }

    /** Visible elements for the agent loop: perceive step. */
    fun readElements(): List<Map<String, Any?>> {
        val root = rootInActiveWindow ?: return emptyList()
        val out = mutableListOf<Map<String, Any?>>()
        collectElements(root, out, 0)
        return out.take(80)
    }

    private fun collectElements(
        node: AccessibilityNodeInfo,
        out: MutableList<Map<String, Any?>>,
        depth: Int
    ) {
        if (depth > 25 || out.size >= 80) return
        val text = node.text?.toString()?.trim().orEmpty()
        val desc = node.contentDescription?.toString()?.trim().orEmpty()
        val label = text.ifEmpty { desc }
        if (label.isNotEmpty() || node.isEditable) {
            val bounds = Rect()
            node.getBoundsInScreen(bounds)
            out.add(
                mapOf(
                    "text" to label,
                    "clickable" to node.isClickable,
                    "editable" to node.isEditable,
                    "password" to node.isPassword,
                    "x" to bounds.centerX(),
                    "y" to bounds.centerY()
                )
            )
        }
        for (i in 0 until node.childCount) {
            node.getChild(i)?.let { collectElements(it, out, depth + 1) }
        }
    }

    /** Type into focused or first editable field. Never password. */
    fun typeText(value: String): Boolean {
        if (isSecureScreen()) return false
        val root = rootInActiveWindow ?: return false
        val field = findEditable(root, 0) ?: return false
        if (field.isPassword) return false
        field.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
        field.performAction(AccessibilityNodeInfo.ACTION_CLICK)
        val args = Bundle()
        args.putCharSequence(
            AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE,
            value
        )
        return field.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
    }

    private fun findEditable(
        node: AccessibilityNodeInfo,
        depth: Int
    ): AccessibilityNodeInfo? {
        if (depth > 25) return null
        if (node.isEditable && !node.isPassword && node.isFocused) return node
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            val found = findEditable(child, depth + 1)
            if (found != null) return found
        }
        if (node.isEditable && !node.isPassword) return node
        return null
    }

    fun goBack(): Boolean = performGlobalAction(GLOBAL_ACTION_BACK)
    fun goHome(): Boolean = performGlobalAction(GLOBAL_ACTION_HOME)

    fun scrollBackward(): Boolean {
        val root = rootInActiveWindow ?: return false
        val scrollable = findScrollable(root, 0) ?: return false
        return scrollable.performAction(
            AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD
        )
    }

    /** Launch installed app by label (partial) or package id. */
    fun openAppByName(name: String): Boolean {
        val query = name.trim().lowercase()
        if (query.isEmpty()) return false
        val pm = packageManager
        val launch = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val apps = pm.queryIntentActivities(launch, 0)
        val match = apps.firstOrNull {
            it.loadLabel(pm).toString().lowercase() == query ||
                it.activityInfo.packageName.lowercase() == query
        } ?: apps.firstOrNull {
            it.loadLabel(pm).toString().lowercase().contains(query)
        } ?: return false
        val intent = pm.getLaunchIntentForPackage(match.activityInfo.packageName)
            ?: return false
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
        return true
    }
}
