package com.appactor.appactor_flutter

import android.app.Activity
import java.lang.ref.WeakReference
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONException
import org.json.JSONObject
import com.appactor.plugin.AppActorPlugin
import com.appactor.plugin.events.PluginEventListener
import com.appactor.ui.plugin.AppActorUIPlugin
import com.appactor.ui.plugin.UiPluginEventListener

class AppActorFlutterPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private var attachedActivity: WeakReference<Activity>? = null
    private var channel: MethodChannel? = null

    // An engine that never uses AppActor (firebase_messaging's background isolate) gets no
    // events: they would pile up in its channel buffer and log a warning each in debug.
    private var receivesEvents = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "appactor_flutter").also {
            it.setMethodCallHandler(this)
        }
        AppActorPlugin.setContext(binding.applicationContext)
        engines.add(this)
        if (engines.size == 1) {
            AppActorPlugin.eventListener = eventListener
            AppActorUIPlugin.eventListener = uiEventListener
            AppActorPlugin.startEventListening()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        onDetachedFromActivity()
        channel?.setMethodCallHandler(null)
        engines.remove(this)
        clearOwnedHandlers()
        if (engines.isEmpty()) {
            AppActorPlugin.stopEventListening()
            if (AppActorPlugin.eventListener === eventListener) {
                AppActorPlugin.eventListener = null
            }
            if (AppActorUIPlugin.eventListener === uiEventListener) {
                AppActorUIPlugin.eventListener = null
            }
        }
    }

    // Only detach and hot restart invalidate this engine's Dart UI handlers.
    private fun clearOwnedHandlers(includeUi: Boolean = true, onComplete: () -> Unit = {}) {
        val names = if (includeUi) actionOwners.filterValues { it === this }.keys else emptySet()
        val clearUrl = includeUi && urlOpenerOwner?.get() === this
        val clearIdentity = identityTokenProviderOwner?.get() === this
        actionOwners.keys.removeAll(names)
        if (clearUrl) urlOpenerOwner = null
        if (clearIdentity) identityTokenProviderOwner = null

        var pending = names.size + listOf(clearUrl, clearIdentity).count { it }
        if (pending == 0) return onComplete()
        val completed: (String) -> Unit = {
            postToMain { if (--pending == 0) onComplete() }
        }
        for (name in names) {
            val json = JSONObject().put("name", name).toString()
            AppActorUIPlugin.execute("unregister_screen_action", json, completed)
        }
        if (clearUrl) {
            AppActorUIPlugin.execute("set_url_opener_enabled", """{"enabled":false}""", completed)
        }
        if (clearIdentity) {
            AppActorPlugin.execute("set_identity_token_provider_enabled", """{"enabled":false}""", completed)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "listen" -> {
                val wasListening = receivesEvents
                receivesEvents = true
                if (wasListening) {
                    val coldStart = call.argument<Boolean>("cold_start") ?: true
                    clearOwnedHandlers(includeUi = coldStart) { result.success(null) }
                } else {
                    result.success(null)
                }
            }
            "execute" -> {
                val method = call.argument<String>("method")
                    ?: return result.error("MISSING_METHOD", "method argument is required", null)
                val json = call.argument<String>("json") ?: "{}"
                var rollbackOwnership: ((String) -> Unit)? = null
                when (method) {
                    "register_screen_action" -> {
                        val name = trimmedActionName(json)
                        if (name != null) {
                            val alreadyOwned = actionOwners.put(name, this) === this
                            rollbackOwnership = { response ->
                                if (!alreadyOwned && isErrorEnvelope(response) && actionOwners[name] === this) {
                                    actionOwners.remove(name)
                                }
                            }
                        }
                    }
                    "unregister_screen_action" -> {
                        val name = trimmedActionName(json)
                        if (name != null) {
                            val owner = actionOwners[name]
                            if (owner != null && owner !== this) {
                                return result.success("""{"success":true}""")
                            }
                            actionOwners.remove(name)
                        }
                    }
                    "set_url_opener_enabled" -> {
                        val enabled = boolFlag("enabled", json)
                        if (enabled == true) {
                            urlOpenerOwner = WeakReference(this)
                            rollbackOwnership = { response ->
                                if (isErrorEnvelope(response) && urlOpenerOwner?.get() === this) {
                                    urlOpenerOwner = null
                                }
                            }
                        } else if (enabled == false) {
                            val owner = urlOpenerOwner?.get()
                            if (owner != null && owner !== this) {
                                return result.success("""{"success":true}""")
                            }
                            urlOpenerOwner = null
                        }
                    }
                    "set_identity_token_provider_enabled" -> {
                        val enabled = boolFlag("enabled", json)
                        if (enabled == true) {
                            identityTokenProviderOwner = WeakReference(this)
                            rollbackOwnership = { response ->
                                if (isErrorEnvelope(response) && identityTokenProviderOwner?.get() === this) {
                                    identityTokenProviderOwner = null
                                }
                            }
                        } else if (enabled == false) {
                            val owner = identityTokenProviderOwner?.get()
                            if (owner != null && owner !== this) {
                                return result.success("""{"success":true}""")
                            }
                            identityTokenProviderOwner = null
                        }
                    }
                }
                if (method in uiMethods) {
                    AppActorUIPlugin.execute(method, json) { response ->
                        postToMain {
                            rollbackOwnership?.invoke(response)
                            result.success(response)
                        }
                    }
                } else {
                    AppActorPlugin.execute(method, json) { response ->
                        postToMain {
                            rollbackOwnership?.invoke(response)
                            result.success(response)
                        }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        attachedActivity?.let { attachments.remove(it) }
        attachedActivity = WeakReference(binding.activity).also { attachments.add(it) }
        AppActorPlugin.setActivity(binding.activity)
        AppActorUIPlugin.setActivity(binding.activity)
    }

    override fun onDetachedFromActivity() {
        val previous = attachedActivity ?: return
        attachedActivity = null
        // Compare the attachment itself. Two engines can share one Activity.
        val wasActive = attachments.lastOrNull() === previous
        attachments.remove(previous)
        if (wasActive) {
            attachments.removeAll {
                val activity = it.get()
                activity == null || activity.isFinishing || activity.isDestroyed
            }
            val active = currentActivity
            AppActorPlugin.setActivity(active)
            AppActorUIPlugin.setActivity(active)
        }
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        onDetachedFromActivity()
    }

    companion object {
        internal val uiMethods: Set<String> = setOf(
            "get_ui_bridge_info",
            "check_ui_capabilities",
            "configure_ui",
            "preload_placement",
            "present_placement",
            "present_preview",
            "dismiss_screen",
            "register_screen_action",
            "unregister_screen_action",
            "complete_screen_action",
            "set_url_opener_enabled",
            "complete_url_open",
            "recover_presentation",
        )

        // Engines can attach to activities in a different order from engine registration.
        private val attachments = mutableListOf<WeakReference<Activity>>()
        internal val currentActivity: Activity? get() = attachments.lastOrNull()?.get()
        private val mainHandler by lazy { Handler(Looper.getMainLooper()) }
        internal var postToMain: (() -> Unit) -> Unit = { block -> mainHandler.post(block) }

        // The SDK has one event listener per process; firebase_messaging's background
        // handler starts a second engine that registers this plugin again. Main thread only.
        private val engines = mutableListOf<AppActorFlutterPlugin>()
        private val actionOwners = mutableMapOf<String, AppActorFlutterPlugin>()
        private var urlOpenerOwner: WeakReference<AppActorFlutterPlugin>? = null
        private var identityTokenProviderOwner: WeakReference<AppActorFlutterPlugin>? = null

        private val eventListener = PluginEventListener { name: String, json: String ->
            postToMain { deliver(name, json) }
        }

        private val uiEventListener = UiPluginEventListener { name: String, json: String ->
            postToMain { deliver(name, json) }
        }

        private fun parseJsonObject(json: String): JSONObject? = try {
            JSONObject(json)
        } catch (_: JSONException) {
            null
        }

        private fun trimmedActionName(json: String): String? {
            val obj = parseJsonObject(json) ?: return null
            val raw = obj.opt("name") as? String ?: return null
            return raw.trim().takeIf { it.isNotEmpty() }
        }

        private fun boolFlag(key: String, json: String): Boolean? {
            val obj = parseJsonObject(json) ?: return null
            return obj.opt(key) as? Boolean
        }

        private fun isErrorEnvelope(response: String): Boolean {
            val obj = parseJsonObject(response) ?: return false
            return obj.has("error") && !obj.isNull("error")
        }

        private fun completeUnavailable(name: String, json: String) {
            val request = parseJsonObject(json) ?: return
            val callId = request.opt("call_id") as? String ?: return
            val reply = JSONObject().put("call_id", callId)
            when (name) {
                "screen_action_requested" -> {
                    (request.opt("action_id") as? String)?.let { reply.put("action_id", it) }
                    reply.put("status", "unavailable")
                    AppActorUIPlugin.execute("complete_screen_action", reply.toString()) {}
                }
                "screen_url_open_requested" -> {
                    reply.put("opened", false)
                    AppActorUIPlugin.execute("complete_url_open", reply.toString()) {}
                }
            }
        }

        internal fun deliver(name: String, json: String) {
            val event = mapOf<String, Any>("name" to name, "json" to json)
            when (name) {
                "screen_action_requested" -> {
                    val owner = actionOwners[trimmedActionName(json)] ?: return completeUnavailable(name, json)
                    if (owner.receivesEvents) owner.channel?.invokeMethod("event", event)
                }
                "screen_url_open_requested" -> {
                    val owner = urlOpenerOwner?.get() ?: return completeUnavailable(name, json)
                    if (owner.receivesEvents) owner.channel?.invokeMethod("event", event)
                }
                "identity_token_requested" -> {
                    val owner = identityTokenProviderOwner?.get() ?: return
                    if (owner.receivesEvents) owner.channel?.invokeMethod("event", event)
                }
                else -> {
                    engines.forEach { engine ->
                        if (engine.receivesEvents) engine.channel?.invokeMethod("event", event)
                    }
                }
            }
        }
    }
}
