package com.appactor.appactor_flutter

import android.app.Activity
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import android.content.Context
import com.appactor.plugin.AppActorPlugin
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.setMain
import org.mockito.ArgumentCaptor
import org.mockito.Mockito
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
    fun secondEngine_detaching_keepsEventsForTheFirst() {
        val appMessenger = Mockito.mock(BinaryMessenger::class.java)
        val app = attach(appMessenger)
        val second = attach()
        listen(app)

        detach(second)
        assertNotNull(AppActorPlugin.eventListener)
        AppActorFlutterPlugin.deliver("customer_info_updated", "{}")
        assertEquals(1, appMessenger.eventsSent())

        detach(app)
        assertNull(AppActorPlugin.eventListener)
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
            "set_integration_identifier",
            "update_attribution",
            "set_push_token",
            "collect_iab_tcf_consent",
            "collect_attribution_from_url",
            "collect_device_identifiers",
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
}
