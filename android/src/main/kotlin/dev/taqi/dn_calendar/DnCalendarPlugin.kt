package dev.taqi.dn_calendar

import io.flutter.embedding.engine.plugins.FlutterPlugin

/**
 * Registered when the engine starts, because pubspec.yaml names it under
 * `dartnative: plugin: platforms: android:`. It loads libdn_calendar.so
 * (which runs the C++ bridge's JNI_OnLoad) and keeps the application context
 * for the bridge. Nothing here talks to Dart.
 */
class DnCalendarPlugin : FlutterPlugin {
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        DnCalendarBridge.appContext = binding.applicationContext
        try {
            System.loadLibrary("dn_calendar")
        } catch (e: UnsatisfiedLinkError) {
            android.util.Log.e("DnCalendar", "libdn_calendar.so did not load: ${e.message}")
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        DnCalendarBridge.appContext = null
    }
}
