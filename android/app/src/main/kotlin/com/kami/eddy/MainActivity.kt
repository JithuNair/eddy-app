package com.kami.eddy

import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterFragmentActivity(), EventChannel.StreamHandler {
    private var observer: ContentObserver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.kami.eddy/motion")
            .setStreamHandler(this)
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
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
