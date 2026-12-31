package com.appactor.appactor_flutter

import android.app.Activity
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import android.content.Context
import com.appactor.plugin.AppActorPlugin
import com.appactor.ui.plugin.AppActorUIPlugin
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import org.json.JSONObject
import org.mockito.ArgumentCaptor
import org.mockito.Mockito
import org.mockito.stubbing.Answer
import java.lang.ref.WeakReference
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

@OptIn(ExperimentalCoroutinesApi::class)
internal class AppActorFlutterPluginTest {
    private val mainDispatcher = StandardTestDispatcher()

    private val attached = mutableListOf<AppActorFlutterPlugin>()

    private lateinit var defaultPostToMain: (() -> Unit) -> Unit

    @BeforeTest
    fun setUp() {
        Dispatchers.setMain(mainDispatcher)
        defaultPostToMain = AppActorFlutterPlugin.postToMain
        AppActorFlutterPlugin.postToMain = { block -> block() }
    }

    @AfterTest
    fun tearDown() {
        attached.toList().forEach(::detach)
        AppActorFlutterPlugin.postToMain = defaultPostToMain
        Dispatchers.resetMain()
    }

    private fun attach(
        messenger: BinaryMessenger = Mockito.mock(BinaryMessenger::class.java),
    ): AppActorFlutterPlugin {
        val binding = Mockito.mock(FlutterPlugin.FlutterPluginBinding::class.java)
        Mockito.`when`(binding.binaryMessenger).thenReturn(messenger)
        Mockito.`when`(binding.applicationContext).thenReturn(Mockito.mock(Context::class.java))
        return AppActorFlutterPlugin().also {
            it.onAttachedToEngine(binding)
            attached += it
        }
    }

    private fun detach(plugin: AppActorFlutterPlugin) {
        attached.remove(plugin)
        plugin.onDetachedFromEngine(Mockito.mock(FlutterPlugin.FlutterPluginBinding::class.java))
    }

    private fun binding(): ActivityPluginBinding {
        val activity = Mockito.mock(Activity::class.java)
        return Mockito.mock(ActivityPluginBinding::class.java).also {
            Mockito.`when`(it.activity).thenReturn(activity)
        }
    }

    @Test
    fun detachRestoresLastLiveActivityInAttachmentOrder() {
        val first = attach()
        val second = attach()
        val third = attach()
        val a = binding()
        val b = binding()
        second.onAttachedToActivity(b)
        first.onAttachedToActivity(a)
        third.onAttachedToActivity(binding())
        detach(third)
        assertEquals(a.activity, AppActorFlutterPlugin.currentActivity)
        detach(first)
        assertEquals(b.activity, AppActorFlutterPlugin.currentActivity)
        detach(second)
        assertNull(AppActorFlutterPlugin.currentActivity)
    }

    @Test
    fun detachSkipsDestroyedActivity() {
        val a = binding()
        attach().onAttachedToActivity(a)
        val next = attach()
        next.onAttachedToActivity(binding())
        Mockito.`when`(a.activity.isDestroyed).thenReturn(true)
        detach(next)
        assertNull(AppActorFlutterPlugin.currentActivity)
    }

    @Test
    fun staleActivityDetachKeepsNewEngine() {
        val first = attach()
        val second = attach()
        val latest = binding()
        first.onAttachedToActivity(binding())
        second.onAttachedToActivity(latest)
        first.onDetachedFromActivityForConfigChanges()
        assertEquals(latest.activity, AppActorFlutterPlugin.currentActivity)
        first.onReattachedToActivityForConfigChanges(latest)
        second.onDetachedFromActivity()
        assertEquals(latest.activity, AppActorFlutterPlugin.currentActivity)
        detach(first)
        assertNull(AppActorFlutterPlugin.currentActivity)
    }

    private fun listen(plugin: AppActorFlutterPlugin) {
        plugin.onMethodCall(MethodCall("listen", null), Mockito.mock(MethodChannel.Result::class.java))
    }

    private fun BinaryMessenger.eventsSent(): Int = Mockito.mockingDetails(this).invocations
        .count { it.method.name == "send" && it.arguments[0] == "appactor_flutter" }

    @Test
    fun events_reachEveryEngineThatListens_andOnlyThose() {
        val appMessenger = Mockito.mock(BinaryMessenger::class.java)
        val secondMessenger = Mockito.mock(BinaryMessenger::class.java)
        val idleMessenger = Mockito.mock(BinaryMessenger::class.java)
        listen(attach(appMessenger))
        listen(attach(secondMessenger))
        attach(idleMessenger)

        AppActorFlutterPlugin.deliver("customer_info_updated", "{}")

        assertEquals(1, appMessenger.eventsSent())
        assertEquals(1, secondMessenger.eventsSent())
        assertEquals(0, idleMessenger.eventsSent())
    }

    @Test
    fun screenActionCallbacks_routeOnlyToOwner_andIgnoreNonOwnerUnregister() {
        val firstMessenger = Mockito.mock(BinaryMessenger::class.java)
        val ownerMessenger = Mockito.mock(BinaryMessenger::class.java)
        val first = attach(firstMessenger)
        val owner = attach(ownerMessenger)
        listen(first)
        listen(owner)

        val firstRegisterResult = Mockito.mock(MethodChannel.Result::class.java)
        first.onMethodCall(
            MethodCall(
                "execute",
                mapOf("method" to "register_screen_action", "json" to """{"name":"apply_coupon"}"""),
            ),
            firstRegisterResult,
        )
        mainDispatcher.scheduler.advanceUntilIdle()
        val firstRegisterCaptor = ArgumentCaptor.forClass(Any::class.java)
        Mockito.verify(firstRegisterResult).success(firstRegisterCaptor.capture())
        assertTrue((firstRegisterCaptor.value as String).contains("\"success\""))

        val ownerRegisterResult = Mockito.mock(MethodChannel.Result::class.java)
        owner.onMethodCall(
            MethodCall(
                "execute",
                mapOf("method" to "register_screen_action", "json" to """{"name":"apply_coupon"}"""),
            ),
            ownerRegisterResult,
        )
        mainDispatcher.scheduler.advanceUntilIdle()
        val ownerRegisterCaptor = ArgumentCaptor.forClass(Any::class.java)
        Mockito.verify(ownerRegisterResult).success(ownerRegisterCaptor.capture())
        assertTrue((ownerRegisterCaptor.value as String).contains("\"success\""))

        val actionEvent = """{"call_id":"c1","name":"apply_coupon"}"""
        AppActorFlutterPlugin.deliver("screen_action_requested", actionEvent)
        assertEquals(0, firstMessenger.eventsSent())
        assertEquals(1, ownerMessenger.eventsSent())

        val nonOwnerUnregister = Mockito.mock(MethodChannel.Result::class.java)
        first.onMethodCall(
            MethodCall(
                "execute",
                mapOf("method" to "unregister_screen_action", "json" to """{"name":"apply_coupon"}"""),
            ),
            nonOwnerUnregister,
        )
        Mockito.verify(nonOwnerUnregister).success("""{"success":true}""")

        AppActorFlutterPlugin.deliver("screen_action_requested", actionEvent)
        assertEquals(0, firstMessenger.eventsSent())
        assertEquals(2, ownerMessenger.eventsSent())

        val ownerUnregister = Mockito.mock(MethodChannel.Result::class.java)
        owner.onMethodCall(
            MethodCall(
                "execute",
                mapOf("method" to "unregister_screen_action", "json" to """{"name":"apply_coupon"}"""),
            ),
            ownerUnregister,
        )
        mainDispatcher.scheduler.advanceUntilIdle()
        AppActorFlutterPlugin.deliver("screen_action_requested", actionEvent)
        assertEquals(0, firstMessenger.eventsSent())
        assertEquals(2, ownerMessenger.eventsSent())
    }

    @Test
    fun identityTokenProviderCallbacks_routeOnlyToOwner_ignoreNonOwnerDisable_andClearOnDetach() {
        val firstMessenger = Mockito.mock(BinaryMessenger::class.java)
        val ownerMessenger = Mockito.mock(BinaryMessenger::class.java)
        val first = attach(firstMessenger)
        val owner = attach(ownerMessenger)
        listen(first)
        listen(owner)

        val firstEnable = Mockito.mock(MethodChannel.Result::class.java)
        first.onMethodCall(
            MethodCall(
                "execute",
                mapOf("method" to "set_identity_token_provider_enabled", "json" to """{"enabled":true}"""),
            ),
            firstEnable,
        )
        mainDispatcher.scheduler.advanceUntilIdle()
        val firstEnableCaptor = ArgumentCaptor.forClass(Any::class.java)
        Mockito.verify(firstEnable).success(firstEnableCaptor.capture())
        assertTrue((firstEnableCaptor.value as String).contains("\"success\""))

        val ownerEnable = Mockito.mock(MethodChannel.Result::class.java)
        owner.onMethodCall(
            MethodCall(
                "execute",
                mapOf("method" to "set_identity_token_provider_enabled", "json" to """{"enabled":true}"""),
            ),
            ownerEnable,
        )
        mainDispatcher.scheduler.advanceUntilIdle()
        val ownerEnableCaptor = ArgumentCaptor.forClass(Any::class.java)
        Mockito.verify(ownerEnable).success(ownerEnableCaptor.capture())
        assertTrue((ownerEnableCaptor.value as String).contains("\"success\""))

        val eventJson = """{"call_id":"id_1","force_refresh":true}"""
        AppActorFlutterPlugin.deliver("identity_token_requested", eventJson)
        assertEquals(0, firstMessenger.eventsSent())
        assertEquals(1, ownerMessenger.eventsSent())

        val nonOwnerDisable = Mockito.mock(MethodChannel.Result::class.java)
        first.onMethodCall(
            MethodCall(
                "execute",
                mapOf("method" to "set_identity_token_provider_enabled", "json" to """{"enabled":false}"""),
            ),
            nonOwnerDisable,
        )
        Mockito.verify(nonOwnerDisable).success("""{"success":true}""")

        AppActorFlutterPlugin.deliver("identity_token_requested", eventJson)
        assertEquals(0, firstMessenger.eventsSent())
        assertEquals(2, ownerMessenger.eventsSent())

        detach(owner)
        AppActorFlutterPlugin.deliver("identity_token_requested", eventJson)
        assertEquals(0, firstMessenger.eventsSent())
        assertEquals(2, ownerMessenger.eventsSent())
    }

    private fun register(plugin: AppActorFlutterPlugin, method: String, json: String) {
        plugin.onMethodCall(
            MethodCall("execute", mapOf("method" to method, "json" to json)),
            Mockito.mock(MethodChannel.Result::class.java),
        )
    }

    private fun reconnect(plugin: AppActorFlutterPlugin, coldStart: Boolean) {
        val result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(MethodCall("listen", mapOf("cold_start" to coldStart)), result)
        mainDispatcher.scheduler.advanceUntilIdle()
        Mockito.verify(result).success(null)
    }

    @Test
    fun resetListen_keepsActionsAndUrlOpenerButClearsIdentityProvider() {
        val messenger = Mockito.mock(BinaryMessenger::class.java)
        val owner = attach(messenger)
        listen(owner)
        register(owner, "register_screen_action", """{"name":"review"}""")
        register(owner, "set_url_opener_enabled", """{"enabled":true}""")
        register(owner, "set_identity_token_provider_enabled", """{"enabled":true}""")
        mainDispatcher.scheduler.advanceUntilIdle()

        reconnect(owner, coldStart = false)
        AppActorFlutterPlugin.deliver("screen_action_requested", """{"name":"review"}""")
        assertEquals(1, messenger.eventsSent())
        AppActorFlutterPlugin.deliver("screen_url_open_requested", """{"url":"app://help"}""")
        assertEquals(2, messenger.eventsSent())
        AppActorFlutterPlugin.deliver("identity_token_requested", """{"call_id":"id_1"}""")
        assertEquals(2, messenger.eventsSent())
    }

    @Test
    fun hotRestartListen_clearsOnlyTheRestartingEnginesActionsAndUrlOpener() {
        val ownerMessenger = Mockito.mock(BinaryMessenger::class.java)
        val otherMessenger = Mockito.mock(BinaryMessenger::class.java)
        val owner = attach(ownerMessenger)
        val other = attach(otherMessenger)
        listen(owner)
        listen(other)

        register(owner, "register_screen_action", """{"name":"review"}""")
        register(owner, "register_screen_action", """{"name":"notify"}""")
        register(owner, "set_url_opener_enabled", """{"enabled":true}""")
        register(other, "register_screen_action", """{"name":"help"}""")
        mainDispatcher.scheduler.advanceUntilIdle()

        fun deliverRequests() {
            for (name in listOf("review", "notify", "help")) {
                AppActorFlutterPlugin.deliver("screen_action_requested", """{"name":"$name"}""")
            }
            AppActorFlutterPlugin.deliver("screen_url_open_requested", """{"url":"app://help"}""")
        }
        deliverRequests()
        assertEquals(3, ownerMessenger.eventsSent())
        assertEquals(1, otherMessenger.eventsSent())

        reconnect(owner, coldStart = true)
        deliverRequests()
        assertEquals(3, ownerMessenger.eventsSent())
        assertEquals(2, otherMessenger.eventsSent())
    }

    @Test
    fun requestsWithoutOwner_completeImmediately() {
        val replies = mutableListOf<Pair<String, JSONObject>>()
        val capture = Answer<Any?> { call ->
            assertEquals("execute", call.method.name)
            replies += call.getArgument<String>(0) to JSONObject(call.getArgument<String>(1))
            null
        }
        Mockito.mockStatic(AppActorUIPlugin::class.java, capture).use {
            AppActorFlutterPlugin.deliver(
                "screen_action_requested",
                """{"call_id":"c1","action_id":"a1","name":"missing"}""",
            )
            AppActorFlutterPlugin.deliver(
                "screen_url_open_requested",
                """{"call_id":"c2","url":"app://help"}""",
            )
        }
        assertEquals(listOf("complete_screen_action", "complete_url_open"), replies.map { it.first })
        val action = replies[0].second
        assertEquals("c1", action.get("call_id"))
        assertEquals("a1", action.get("action_id"))
        assertEquals("unavailable", action.get("status"))
        val url = replies[1].second
        assertEquals("c2", url.get("call_id"))
        assertEquals(false, url.get("opened"))
    }

    @Test
    fun hotRestartListen_onOwningEngine_clearsStaleIdentityTokenProviderOwner() {
        val otherMessenger = Mockito.mock(BinaryMessenger::class.java)
        val ownerMessenger = Mockito.mock(BinaryMessenger::class.java)
        val other = attach(otherMessenger)
        val owner = attach(ownerMessenger)
        listen(other)
        listen(owner)

        val enableResult = Mockito.mock(MethodChannel.Result::class.java)
        owner.onMethodCall(
            MethodCall(
                "execute",
                mapOf("method" to "set_identity_token_provider_enabled", "json" to """{"enabled":true}"""),
            ),
            enableResult,
        )
        mainDispatcher.scheduler.advanceUntilIdle()

        val eventJson = """{"call_id":"id_hr","force_refresh":false}"""
        // Non-owning engine re-listening must not clear the owner.
        listen(other)
        AppActorFlutterPlugin.deliver("identity_token_requested", eventJson)
        assertEquals(0, otherMessenger.eventsSent())
        assertEquals(1, ownerMessenger.eventsSent())

        // Hot Restart re-listen on owning engine clears stale ownership.
        listen(owner)
        mainDispatcher.scheduler.advanceUntilIdle()
        AppActorFlutterPlugin.deliver("identity_token_requested", eventJson)
        assertEquals(0, otherMessenger.eventsSent())
        assertEquals(1, ownerMessenger.eventsSent())
    }

    @Test
    fun secondEngine_detaching_keepsEventsForTheFirst() {
        val appMessenger = Mockito.mock(BinaryMessenger::class.java)
        val app = attach(appMessenger)
        val second = attach()
        listen(app)

        detach(second)
        assertNotNull(AppActorPlugin.eventListener)
        assertNotNull(AppActorUIPlugin.eventListener)
        AppActorFlutterPlugin.deliver("customer_info_updated", "{}")
        assertEquals(1, appMessenger.eventsSent())

        detach(app)
        assertNull(AppActorPlugin.eventListener)
        assertNull(AppActorUIPlugin.eventListener)
    }

    @Suppress("UNCHECKED_CAST")
    private fun uiPluginActivity(): Activity? {
        val field = AppActorUIPlugin::class.java.getDeclaredField("activityRef")
        field.isAccessible = true
        return (field.get(AppActorUIPlugin) as? WeakReference<Activity>)?.get()
    }

    @Test
    fun activityAttachAndDetachSyncsUIPlugin() {
        val plugin = attach()
        val first = binding()
        val second = binding()

        plugin.onAttachedToActivity(first)
        assertEquals(first.activity, uiPluginActivity())

        val other = attach()
        other.onAttachedToActivity(second)
        assertEquals(second.activity, uiPluginActivity())

        detach(other)
        assertEquals(first.activity, uiPluginActivity())

        detach(plugin)
        assertNull(uiPluginActivity())
    }

    @Test
    fun onMethodCall_execute_routesUiBridgeMethodsToUIPlugin() {
        val plugin = attach()
        assertEquals(13, AppActorFlutterPlugin.uiMethods.size)

        val infoResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(
            MethodCall("execute", mapOf("method" to "get_ui_bridge_info", "json" to "{}")),
            infoResult,
        )
        mainDispatcher.scheduler.advanceUntilIdle()
        val infoCaptor = ArgumentCaptor.forClass(Any::class.java)
        Mockito.verify(infoResult).success(infoCaptor.capture())
        val infoJson = infoCaptor.value as? String
        assertNotNull(infoJson)
        assertTrue(infoJson.contains("\"contract_version\":1"), "Unexpected bridge info: $infoJson")
        assertTrue(infoJson.contains("\"platform\":\"android\""), "Unexpected bridge info: $infoJson")

        val capResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        plugin.onMethodCall(
            MethodCall(
                "execute",
                mapOf(
                    "method" to "check_ui_capabilities",
                    "json" to """{"required":["modal_presentation","screen_events"]}""",
                ),
            ),
            capResult,
        )
        mainDispatcher.scheduler.advanceUntilIdle()
        val capCaptor = ArgumentCaptor.forClass(Any::class.java)
        Mockito.verify(capResult).success(capCaptor.capture())
        val capJson = capCaptor.value as? String
        assertNotNull(capJson)
        assertTrue(capJson.contains("\"supported\":true"), "Unexpected capability check: $capJson")
    }

    @Test
    fun onMethodCall_execute_delegatesToPlugin() {
        val plugin = AppActorFlutterPlugin()
        val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)

        val call = MethodCall("execute", mapOf(
            "method" to "get_sdk_version",
            "json" to "{}"
        ))
        plugin.onMethodCall(call, mockResult)

        // Plugin is not attached to engine so AppActorPlugin.execute won't resolve,
        // but the method call should not return notImplemented.
        Mockito.verify(mockResult, Mockito.never()).notImplemented()
    }

    @Test
    fun onMethodCall_unknownMethod_returnsNotImplemented() {
        val plugin = AppActorFlutterPlugin()
        val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)

        val call = MethodCall("getPlatformVersion", null)
        plugin.onMethodCall(call, mockResult)

        Mockito.verify(mockResult).notImplemented()
    }

    @Test
    fun onMethodCall_execute_missingMethod_returnsError() {
        val plugin = AppActorFlutterPlugin()
        val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)

        val call = MethodCall("execute", mapOf("json" to "{}"))
        plugin.onMethodCall(call, mockResult)

        Mockito.verify(mockResult).error(
            Mockito.eq("MISSING_METHOD"),
            Mockito.anyString(),
            Mockito.isNull()
        )
    }

    @Test
    fun onMethodCall_execute_removedCommandsReturn1003FromNativeRouter() {
        val plugin = attach()
        val removedMethods = listOf(
            "update_attribution",
            "set_push_token",
            "collect_iab_tcf_consent",
            "collect_attribution_from_url",
            "set_ad_consent",
            "enable_install_referrer",
        )
        val registered = AppActorPlugin.registeredMethods
        for (method in removedMethods) {
            assertFalse(registered.contains(method), "Removed method $method must not be registered")
            val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
            val call = MethodCall("execute", mapOf("method" to method, "json" to "{}"))
            plugin.onMethodCall(call, mockResult)
            mainDispatcher.scheduler.advanceUntilIdle()

            val captor = ArgumentCaptor.forClass(Any::class.java)
            Mockito.verify(mockResult).success(captor.capture())
            val response = captor.value as? String
            assertNotNull(response, "Expected JSON envelope string for $method")
            assertTrue(
                Regex("\"code\"\\s*:\\s*1003").containsMatchIn(response),
                "Expected code 1003 for $method, got: $response",
            )
            assertTrue(response.contains("\"error\""), "Expected error envelope for $method, got: $response")
            assertFalse(response.contains("\"success\""), "Unexpected success envelope for $method, got: $response")
        }
    }

    @Test
    fun onMethodCall_execute_getSdkVersionReturnsSuccessEnvelopeFromNativeRouter() {
        val plugin = attach()
        val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
        val call = MethodCall("execute", mapOf("method" to "get_sdk_version", "json" to "{}"))
        plugin.onMethodCall(call, mockResult)
        mainDispatcher.scheduler.advanceUntilIdle()

        val captor = ArgumentCaptor.forClass(Any::class.java)
        Mockito.verify(mockResult).success(captor.capture())
        val response = captor.value as? String
        assertNotNull(response)
        assertTrue(response.contains("\"success\""), "Expected success envelope, got: $response")
        assertFalse(response.contains("\"error\""), "Unexpected error envelope, got: $response")
    }

    @Test
    fun onMethodCall_execute_integrationCommandsAreRegisteredAndValidateDisallowedKeys() {
        val plugin = attach()
        val registered = AppActorPlugin.registeredMethods
        val calls = listOf(
            "set_integration_consent" to """{"purpose":"attribution","decision":"granted"}""",
            "set_integration_identifier" to """{"identifier":"appsflyer_id","value":"af123"}""",
            "set_integration_identifiers" to """{"identifiers":{"appsflyer_id":"af123"}}""",
            "clear_integration_identifier" to """{"identifier":"appsflyer_id"}""",
            "collect_device_identifiers" to """{}""",
        )
        for ((method, json) in calls) {
            assertTrue(registered.contains(method), "Expected $method to be registered")
            val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
            plugin.onMethodCall(MethodCall("execute", mapOf("method" to method, "json" to json)), mockResult)
            mainDispatcher.scheduler.advanceUntilIdle()

            val captor = ArgumentCaptor.forClass(Any::class.java)
            Mockito.verify(mockResult).success(captor.capture())
            val response = captor.value as? String
            assertNotNull(response, "Expected JSON envelope string for $method")
            assertFalse(
                Regex("\"code\"\\s*:\\s*1003").containsMatchIn(response),
                "Expected $method to be dispatched instead of 1003, got: $response",
            )
            assertTrue(
                Regex("\"code\"\\s*:\\s*2001").containsMatchIn(response),
                "Expected unconfigured code 2001 for $method, got: $response",
            )
        }

        val disallowed = listOf(
            """{"identifier":"gps_adid","value":"123e4567-e89b-12d3-a456-426614174000"}""",
            """{"identifier":"meta_external_id","value":"srv_123"}""",
        )
        for (json in disallowed) {
            val mockResult: MethodChannel.Result = Mockito.mock(MethodChannel.Result::class.java)
            plugin.onMethodCall(
                MethodCall("execute", mapOf("method" to "set_integration_identifier", "json" to json)),
                mockResult,
            )
            mainDispatcher.scheduler.advanceUntilIdle()

            val captor = ArgumentCaptor.forClass(Any::class.java)
            Mockito.verify(mockResult).success(captor.capture())
            val response = captor.value as? String
            assertNotNull(response, "Expected JSON envelope string for $json")
            assertTrue(
                Regex("\"code\"\\s*:\\s*1002").containsMatchIn(response),
                "Expected code 1002 for disallowed identifier $json, got: $response",
            )
        }
    }
}
