package com.robotoss.safe_keyboard_flutter

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding

/** Tells [SafeKeyboardBridge] which activity belongs to which engine. */
class SafeKeyboardFlutterPlugin : FlutterPlugin, ActivityAware {
    private var engineId = 0L

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        @Suppress("DEPRECATION")
        engineId = binding.flutterEngine.engineId
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) =
        SafeKeyboardBridge.detachActivity(engineId)

    override fun onAttachedToActivity(binding: ActivityPluginBinding) =
        SafeKeyboardBridge.attachActivity(engineId, binding.activity)

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)

    override fun onDetachedFromActivity() = SafeKeyboardBridge.detachActivity(engineId)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
}
