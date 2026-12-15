package com.strait.warfare

import android.annotation.SuppressLint
import android.app.Activity
import android.content.pm.ApplicationInfo
import android.content.Context
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.speech.tts.TextToSpeech
import android.util.Log
import android.view.Display
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.webkit.ConsoleMessage
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import java.util.Locale

class MainActivity : Activity() {

    private var webView: WebView? = null
    private var tts: TextToSpeech? = null
    @Volatile private var ttsReady = false
    private var utteranceSeq = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        window.setFlags(
            WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED
        )
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val params = window.attributes
            params.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            window.attributes = params
        }

        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.BLACK
        window.navigationBarColor = Color.BLACK

        val isDebuggable = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        WebView.setWebContentsDebuggingEnabled(isDebuggable)

        val root = FrameLayout(this).apply {
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
            setBackgroundColor(Color.BLACK)
        }

        tts = TextToSpeech(this) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            Log.i(TAG, "TextToSpeech ready=$ttsReady")
        }

        val view = createWebView()
        view.addJavascriptInterface(NativeBridge(), "AndroidNative")
        root.addView(view)
        setContentView(root)
        webView = view

        hideSystemBars()
        requestHighestRefreshRate()
        view.loadUrl(START_URL)
    }

    /**
     * 向系統要求目前解析度下支援的最高刷新率（例如 120 / 144 / 165 Hz）。
     * WebView 的 requestAnimationFrame 會跟著面板刷新率跑，遊戲迴圈以 dt 計算，不受幀率影響。
     * 部分系統（如省電模式、HyperOS 的應用刷新率設定）仍可能把應用鎖在 60 Hz。
     */
    @Suppress("DEPRECATION")
    private fun requestHighestRefreshRate() {
        val maybeDisplay: Display? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display
        } else {
            windowManager.defaultDisplay
        }
        val disp: Display = maybeDisplay ?: return
        val current = disp.mode
        val best = disp.supportedModes
            .filter {
                it.physicalWidth == current.physicalWidth &&
                    it.physicalHeight == current.physicalHeight
            }
            .maxByOrNull { it.refreshRate } ?: return
        val params = window.attributes
        if (params.preferredDisplayModeId != best.modeId ||
            params.preferredRefreshRate != best.refreshRate
        ) {
            params.preferredDisplayModeId = best.modeId
            params.preferredRefreshRate = best.refreshRate
            window.attributes = params
        }
        Log.i(TAG, "Requested display mode ${best.modeId} @ ${best.refreshRate} Hz")
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun createWebView(): WebView {
        val view = WebView(this)
        view.layoutParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT
        )
        view.setBackgroundColor(Color.BLACK)
        view.setLayerType(View.LAYER_TYPE_HARDWARE, null)
        view.isVerticalScrollBarEnabled = false
        view.isHorizontalScrollBarEnabled = false
        view.overScrollMode = View.OVER_SCROLL_NEVER
        view.isHapticFeedbackEnabled = true
        view.keepScreenOn = true

        val settings = view.settings
        settings.javaScriptEnabled = true
        settings.domStorageEnabled = true
        settings.mediaPlaybackRequiresUserGesture = false
        settings.allowFileAccess = true
        settings.allowContentAccess = false
        settings.loadWithOverviewMode = true
        settings.useWideViewPort = true
        settings.setSupportZoom(false)
        settings.builtInZoomControls = false
        settings.displayZoomControls = false
        settings.textZoom = 100
        settings.cacheMode = WebSettings.LOAD_DEFAULT
        settings.mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
        settings.offscreenPreRaster = true

        view.webChromeClient = object : WebChromeClient() {
            override fun onConsoleMessage(consoleMessage: ConsoleMessage): Boolean {
                Log.d(
                    TAG,
                    "${consoleMessage.messageLevel()} ${consoleMessage.sourceId()}:" +
                        "${consoleMessage.lineNumber()} ${consoleMessage.message()}"
                )
                return true
            }
        }

        view.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(
                view: WebView,
                request: WebResourceRequest
            ): Boolean {
                val url = request.url.toString()
                return !url.startsWith("file:///android_asset/")
            }

            override fun onRenderProcessGone(
                view: WebView,
                detail: RenderProcessGoneDetail
            ): Boolean {
                Log.w(TAG, "WebView render process gone, crashed=${detail.didCrash()}")
                val parent = view.parent as? ViewGroup
                parent?.removeView(view)
                view.destroy()
                webView = null
                recreate()
                return true
            }
        }

        return view
    }

    private fun hideSystemBars() {
        val controller = WindowCompat.getInsetsController(window, window.decorView)
        controller.systemBarsBehavior =
            WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        controller.hide(WindowInsetsCompat.Type.systemBars())
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            hideSystemBars()
        }
    }

    override fun onResume() {
        super.onResume()
        webView?.onResume()
        webView?.resumeTimers()
        hideSystemBars()
        requestHighestRefreshRate()
    }

    override fun onPause() {
        webView?.onPause()
        webView?.pauseTimers()
        super.onPause()
    }

    override fun onDestroy() {
        webView?.let { view ->
            val parent = view.parent as? ViewGroup
            parent?.removeView(view)
            view.stopLoading()
            view.webChromeClient = null
            view.loadUrl("about:blank")
            view.removeAllViews()
            view.destroy()
        }
        webView = null
        tts?.stop()
        tts?.shutdown()
        tts = null
        ttsReady = false
        super.onDestroy()
    }

    /**
     * 給網頁呼叫的原生介面：播報語音（系統 TextToSpeech）與震動。
     * 網頁端以 window.AndroidNative 存取；沒有安裝對應語言時，網頁會改用字幕。
     */
    inner class NativeBridge {
        @JavascriptInterface
        fun isReady(): Boolean = ttsReady

        @JavascriptInterface
        fun hasLanguage(tag: String): Boolean {
            val engine = tts ?: return false
            if (!ttsReady) return false
            return try {
                engine.isLanguageAvailable(Locale.forLanguageTag(tag)) >= TextToSpeech.LANG_AVAILABLE
            } catch (e: Exception) {
                false
            }
        }

        @JavascriptInterface
        fun speak(text: String, lang: String, rate: Float, pitch: Float, flush: Boolean) {
            val engine = tts ?: return
            if (!ttsReady) return
            runOnUiThread {
                try {
                    engine.language = Locale.forLanguageTag(lang)
                    engine.setSpeechRate(rate)
                    engine.setPitch(pitch)
                    utteranceSeq += 1
                    val mode = if (flush) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
                    engine.speak(text, mode, null, "u$utteranceSeq")
                } catch (e: Exception) {
                    Log.w(TAG, "TTS speak failed", e)
                }
            }
        }

        @JavascriptInterface
        fun stop() {
            runOnUiThread { tts?.stop() }
        }

        @JavascriptInterface
        fun vibrate(pattern: String) {
            val timings = pattern.split(",")
                .mapNotNull { it.trim().toLongOrNull() }
                .map { it.coerceIn(0L, 2000L) }
            if (timings.isEmpty()) return
            val wave = if (timings.first() == 0L) timings else listOf(0L) + timings
            try {
                val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
                } else {
                    @Suppress("DEPRECATION")
                    getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                }
                if (vibrator == null || !vibrator.hasVibrator()) return
                vibrator.vibrate(VibrationEffect.createWaveform(wave.toLongArray(), -1))
            } catch (e: Exception) {
                Log.w(TAG, "vibrate failed", e)
            }
        }
    }

    companion object {
        private const val TAG = "StraitWarfare"
        private const val START_URL = "file:///android_asset/index.html"
    }
}
