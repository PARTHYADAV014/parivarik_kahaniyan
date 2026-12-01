package com.desi.parivarik_kahaniyan

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channelName = "com.desi.parivarik_kahaniyan/system_guard"
    private var methodChannel: MethodChannel? = null

    private val mainHandler = Handler(Looper.getMainLooper())

    private var isPortalActive = false
    private var isSystemDialogActive = false
    private var twoFingerEnabled = true
    private var threeFingerEnabled = true
    private var volumeDoubleEnabled = true

    private var consumeNextVolDownUp = false
    private var lastVolDownTime = 0L

    // Two-finger swipe tracking
    private var twoFingerStartX = FloatArray(2)
    private var twoFingerStartY = FloatArray(2)
    private var twoFingerStartId = IntArray(2) { -1 }
    private var twoFingerSwipeEmitted = false

    private var lastTouchEmitTime = 0L

    private val resetDialogRunnable = Runnable {
        isSystemDialogActive = false
        methodChannel?.invokeMethod("onSystemDialogChanged", false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        methodChannel = MethodChannel(flutterEngine.dartExecutor, channelName)
        methodChannel?.setMethodCallHandler { call, result ->
            handleMethodCall(call, result)
        }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setSecureFlag" -> {
                val secure = call.argument<Boolean>("secure") ?: false
                runOnUiThread {
                    if (secure) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                }
                result.success(null)
            }

            "setPortalActive" -> {
                isPortalActive = call.argument<Boolean>("active") ?: false
                result.success(null)
            }

            "syncTriggerFlags" -> {
                val flags = call.argument<Map<String, Any>>("flags") ?: emptyMap()
                twoFingerEnabled = flags["twoFingerEnabled"] as? Boolean ?: twoFingerEnabled
                threeFingerEnabled = flags["threeFingerEnabled"] as? Boolean ?: threeFingerEnabled
                volumeDoubleEnabled = flags["volumeDoubleEnabled"] as? Boolean ?: volumeDoubleEnabled
                result.success(null)
            }

            "markSystemDialogActive" -> {
                val active = call.argument<Boolean>("active") ?: false
                if (active) {
                    mainHandler.removeCallbacks(resetDialogRunnable)
                    isSystemDialogActive = true
                    methodChannel?.invokeMethod("onSystemDialogChanged", true)
                } else {
                    mainHandler.postDelayed(resetDialogRunnable, 500)
                }
                result.success(null)
            }

            "flushCookies" -> {
                try {
                    CookieManager.getInstance().flush()
                } catch (_: Exception) {
                    // Ignore cookie flush errors
                }
                result.success(null)
            }

            "setKeepScreenOn" -> {
                val keepOn = call.argument<Boolean>("keepOn") ?: false
                runOnUiThread {
                    if (keepOn) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                }
                result.success(null)
            }

            "instantCleanup" -> {
                runInstantCleanup()
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    private fun runInstantCleanup() {
        // 1. Request transient audio focus then abandon after 400ms to cut web audio.
        try {
            val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val focusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .build()
            audioManager.requestAudioFocus(focusRequest)
            mainHandler.postDelayed({
                try {
                    audioManager.abandonAudioFocusRequest(focusRequest)
                } catch (_: Exception) {
                    // Ignore abandon errors
                }
            }, 400)
        } catch (_: Exception) {
            // Ignore audio focus errors
        }

        // 2. Hide soft keyboard.
        try {
            val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
            imm.hideSoftInputFromWindow(window.decorView.windowToken, 0)
        } catch (_: Exception) {
            // Ignore keyboard errors
        }

        // 3. Clear clipboard.
        try {
            val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                clipboard.clearPrimaryClip()
            } else {
                clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
            }
        } catch (_: Exception) {
            // Ignore clipboard errors
        }

        // 4. Flush cookies.
        try {
            CookieManager.getInstance().flush()
        } catch (_: Exception) {
            // Ignore cookie flush errors
        }
    }

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        methodChannel = null
        super.onDestroy()
    }

    // --- System Dialog & Focus Guards ---

    override fun startActivityForResult(intent: Intent?, requestCode: Int, options: Bundle?) {
        mainHandler.removeCallbacks(resetDialogRunnable)
        isSystemDialogActive = true
        methodChannel?.invokeMethod("onSystemDialogChanged", true)
        super.startActivityForResult(intent, requestCode, options)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        mainHandler.removeCallbacks(resetDialogRunnable)
        mainHandler.postDelayed(resetDialogRunnable, 500)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        mainHandler.removeCallbacks(resetDialogRunnable)
        mainHandler.postDelayed(resetDialogRunnable, 500)
    }

    override fun onResume() {
        super.onResume()
        if (isSystemDialogActive) {
            mainHandler.removeCallbacks(resetDialogRunnable)
            mainHandler.postDelayed(resetDialogRunnable, 500)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus && isPortalActive && !isSystemDialogActive) {
            methodChannel?.invokeMethod("focusLost", null)
        }
    }

    // --- Hardware Key & Multi-Touch Triggers ---

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (isPortalActive && volumeDoubleEnabled &&
            event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN
        ) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                val now = System.currentTimeMillis()
                if (now - lastVolDownTime < 600) {
                    methodChannel?.invokeMethod("volumeDoublePress", null)
                    consumeNextVolDownUp = true
                    lastVolDownTime = 0
                    return true
                }
                lastVolDownTime = now
            } else if (event.action == KeyEvent.ACTION_UP && consumeNextVolDownUp) {
                consumeNextVolDownUp = false
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (isPortalActive) {
            val now = System.currentTimeMillis()

            // Throttled touch activity emit.
            if (ev.actionMasked == MotionEvent.ACTION_DOWN ||
                ev.actionMasked == MotionEvent.ACTION_MOVE
            ) {
                if (now - lastTouchEmitTime >= 2000) {
                    lastTouchEmitTime = now
                    methodChannel?.invokeMethod("nativeTouchActivity", null)
                }
            }

            // Three-finger tap.
            if (threeFingerEnabled &&
                ev.actionMasked == MotionEvent.ACTION_POINTER_DOWN &&
                ev.pointerCount >= 3
            ) {
                methodChannel?.invokeMethod("threeFingerTap", null)
            }

            // Two-finger parallel swipe.
            if (twoFingerEnabled) {
                handleTwoFingerSwipe(ev)
            }
        }
        return super.dispatchTouchEvent(ev)
    }

    private fun handleTwoFingerSwipe(ev: MotionEvent) {
        when (ev.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                resetTwoFingerTracking()
            }

            MotionEvent.ACTION_POINTER_DOWN -> {
                if (ev.pointerCount == 2) {
                    twoFingerStartId[0] = ev.getPointerId(0)
                    twoFingerStartId[1] = ev.getPointerId(1)
                    twoFingerStartX[0] = ev.getX(0)
                    twoFingerStartY[0] = ev.getY(0)
                    twoFingerStartX[1] = ev.getX(1)
                    twoFingerStartY[1] = ev.getY(1)
                    twoFingerSwipeEmitted = false
                } else if (ev.pointerCount > 2) {
                    resetTwoFingerTracking()
                }
            }

            MotionEvent.ACTION_MOVE -> {
                if (!twoFingerSwipeEmitted &&
                    twoFingerStartId[0] != -1 && twoFingerStartId[1] != -1 &&
                    ev.pointerCount == 2
                ) {
                    val idx0 = ev.findPointerIndex(twoFingerStartId[0])
                    val idx1 = ev.findPointerIndex(twoFingerStartId[1])
                    if (idx0 != -1 && idx1 != -1) {
                        val dx0 = ev.getX(idx0) - twoFingerStartX[0]
                        val dy0 = ev.getY(idx0) - twoFingerStartY[0]
                        val dx1 = ev.getX(idx1) - twoFingerStartX[1]
                        val dy1 = ev.getY(idx1) - twoFingerStartY[1]

                        val density = resources.displayMetrics.density
                        val threshold = 50f * density

                        val dist0 = Math.hypot(dx0.toDouble(), dy0.toDouble())
                        val dist1 = Math.hypot(dx1.toDouble(), dy1.toDouble())

                        if (dist0 >= threshold && dist1 >= threshold) {
                            val len0 = Math.hypot(dx0.toDouble(), dy0.toDouble())
                            val len1 = Math.hypot(dx1.toDouble(), dy1.toDouble())
                            if (len0 > 0 && len1 > 0) {
                                val dot = (dx0 * dx1 + dy0 * dy1) / (len0 * len1)
                                if (dot > 0.7) {
                                    twoFingerSwipeEmitted = true
                                    methodChannel?.invokeMethod("twoFingerSwipe", null)
                                }
                            }
                        }
                    }
                }
            }

            MotionEvent.ACTION_POINTER_UP,
            MotionEvent.ACTION_UP,
            MotionEvent.ACTION_CANCEL -> {
                resetTwoFingerTracking()
            }
        }
    }

    private fun resetTwoFingerTracking() {
        twoFingerStartId[0] = -1
        twoFingerStartId[1] = -1
        twoFingerSwipeEmitted = false
    }
}
