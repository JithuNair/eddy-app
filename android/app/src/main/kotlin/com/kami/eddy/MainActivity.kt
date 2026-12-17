package com.kami.eddy

import android.content.Intent
import android.database.ContentObserver
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity(), EventChannel.StreamHandler {
    private var observer: ContentObserver? = null
    private var nfcChannel: MethodChannel? = null
    private var pendingTagPayload: Map<String, Any?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractNfcPayload(intent)?.let { payload ->
            pendingTagPayload = payload
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val payload = extractNfcPayload(intent) ?: return
        val channel = nfcChannel
        if (channel != null) {
            channel.invokeMethod("onTagIntent", payload)
        } else {
            pendingTagPayload = payload
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.kami.eddy/motion")
            .setStreamHandler(this)

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.kami.eddy/nfc_intent")
        nfcChannel = channel
        AnchorsNagService.onStateChanged = { active ->
            Handler(Looper.getMainLooper()).post {
                nfcChannel?.invokeMethod("onWaterNagStateChanged", active)
            }
        }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialTagPayload" -> {
                    val payload = pendingTagPayload
                    pendingTagPayload = null
                    result.success(payload)
                }
                "getNfcStatus" -> {
                    val adapter = NfcAdapter.getDefaultAdapter(this)
                    val status = when {
                        adapter == null -> "unsupported"
                        !adapter.isEnabled -> "disabled"
                        else -> "enabled"
                    }
                    result.success(status)
                }
                "openNfcSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_NFC_SETTINGS))
                    } catch (_: Exception) {
                        try {
                            startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS))
                        } catch (_: Exception) {
                        }
                    }
                    result.success(null)
                }
                "startWaterNag" -> {
                    val confirmTagKey = call.argument<String>("confirmTagKey") ?: ""
                    val salt = call.argument<String>("salt") ?: ""
                    val maxMinutes = call.argument<Int>("maxMinutes") ?: 3
                    val serviceIntent = Intent(this, AnchorsNagService::class.java).apply {
                        action = AnchorsNagService.ACTION_START
                        putExtra(AnchorsNagService.EXTRA_CONFIRM_TAG_KEY, confirmTagKey)
                        putExtra(AnchorsNagService.EXTRA_SALT, salt)
                        putExtra(AnchorsNagService.EXTRA_MAX_MINUTES, maxMinutes)
                    }
                    ContextCompat.startForegroundService(this, serviceIntent)
                    result.success(true)
                }
                "stopWaterNag" -> {
                    val serviceIntent = Intent(this, AnchorsNagService::class.java).apply {
                        action = AnchorsNagService.ACTION_STOP
                    }
                    startService(serviceIntent)
                    result.success(true)
                }
                "isWaterNagActive" -> {
                    result.success(AnchorsNagService.isActive(this))
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun extractNfcPayload(intent: Intent?): Map<String, Any?>? {
        if (intent == null) return null
        val data = intent.data
        val isAnchorUri = data != null && data.scheme == "eddy" && data.host == "anchor"
        val isNfcAction = intent.action == NfcAdapter.ACTION_NDEF_DISCOVERED ||
            intent.action == NfcAdapter.ACTION_TAG_DISCOVERED ||
            intent.action == NfcAdapter.ACTION_TECH_DISCOVERED
        if (!isAnchorUri && !isNfcAction) return null

        val idParam = if (isAnchorUri) data?.getQueryParameter("id") else null
        val tag: Tag? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(NfcAdapter.EXTRA_TAG, Tag::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(NfcAdapter.EXTRA_TAG)
        }
        val uidBytes = tag?.id ?: intent.getByteArrayExtra(NfcAdapter.EXTRA_ID)
        val uidHex = uidBytes?.joinToString("") { "%02x".format(it) }

        if (idParam.isNullOrEmpty() && uidHex.isNullOrEmpty()) return null

        val consumedByWaterNag = AnchorsNagService.tryHandleConfirmTag(this, idParam, uidHex)
        return mapOf(
            "id" to idParam,
            "uidHex" to uidHex,
            "consumedByWaterNag" to consumedByWaterNag
        )
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        // Flutter watches TRANSITION_ANIMATION_SCALE, which can change independently.
        val key = Settings.Global.ANIMATOR_DURATION_SCALE
        val listener = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) {
                events.success(Settings.Global.getFloat(contentResolver, key, 1f) == 0f)
            }
        }
        observer = listener
        contentResolver.registerContentObserver(Settings.Global.getUriFor(key), false, listener)
        listener.onChange(false)
    }

    override fun onCancel(arguments: Any?) {
        observer?.let { contentResolver.unregisterContentObserver(it) }
        observer = null
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        onCancel(null)
        AnchorsNagService.onStateChanged = null
        nfcChannel?.setMethodCallHandler(null)
        nfcChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
