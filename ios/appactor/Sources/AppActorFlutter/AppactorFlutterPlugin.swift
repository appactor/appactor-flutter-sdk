import Foundation
import Flutter
import AppActorPlugin

public class AppActorFlutterPlugin: NSObject, FlutterPlugin {
    // The SDK has one delegate per process; flutter_local_notifications' background actions
    // start a second engine that registers this plugin again. Main thread only.
    private static var engines: [AppActorFlutterPlugin] = []
    private static var actionOwners: [String: AppActorFlutterPlugin] = [:]
    private static weak var permissionOwner: AppActorFlutterPlugin?
    private static weak var urlOpenerOwner: AppActorFlutterPlugin?
    private static weak var identityTokenProviderOwner: AppActorFlutterPlugin?
    // The SDK holds its delegates weakly.
    private static let eventRelay = EventRelay()

    private static let uiMethods: Set<String> = [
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
        "set_permission_handler_enabled",
        "complete_permission_request",
        "set_url_opener_enabled",
        "complete_url_open",
        "recover_presentation",
    ]

    private var channel: FlutterMethodChannel?

    // An engine that never uses AppActor gets no events: they would pile up in its channel
    // buffer, and a message to an engine that isn't running yet asserts.
    private var receivesEvents = false

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "appactor_flutter", binaryMessenger: registrar.messenger())
        let instance = AppActorFlutterPlugin()
        instance.channel = channel
        registrar.addMethodCallDelegate(instance, channel: channel)
        // The engine calls detachFromEngine(for:) only on published objects.
        registrar.publish(instance)
        engines.append(instance)
        if engines.count == 1 {
            AppActorPlugin.shared.delegate = eventRelay
            AppActorUIPlugin.shared.delegate = eventRelay
            MainActor.assumeIsolated {
                AppActorPlugin.shared.startEventListening()
            }
        }
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "listen":
            let wasListening = receivesEvents
            receivesEvents = true
            if wasListening && Self.identityTokenProviderOwner === self {
                Self.identityTokenProviderOwner = nil
                Task { @MainActor in
                    if Self.identityTokenProviderOwner == nil {
                        _ = await AppActorPlugin.shared.execute(
                            method: "set_identity_token_provider_enabled",
                            withJson: #"{"enabled":false}"#
                        )
                    }
                    DispatchQueue.main.async {
                        result(nil)
                    }
                }
                return
            }
            result(nil)
        case "execute":
            guard let args = call.arguments as? [String: Any],
                  let method = args["method"] as? String else {
                result(FlutterMethodNotImplemented)
                return
            }
            let json = args["json"] as? String ?? "{}"
            var rollbackOwnership: ((String) -> Void)?
            switch method {
            case "register_screen_action":
                if let name = Self.trimmedActionName(from: json) {
                    Self.actionOwners[name] = self
                    rollbackOwnership = { [weak self] response in
                        guard let self, Self.isErrorEnvelope(response),
                              Self.actionOwners[name] === self else { return }
                        Self.actionOwners.removeValue(forKey: name)
                    }
                }
            case "unregister_screen_action":
                if let name = Self.trimmedActionName(from: json) {
                    if let owner = Self.actionOwners[name], owner !== self {
                        result(#"{"success":true}"#)
                        return
                    }
                    Self.actionOwners.removeValue(forKey: name)
                }
            case "set_permission_handler_enabled":
                if let enabled = Self.boolFlag(named: "enabled", from: json) {
                    if enabled {
                        Self.permissionOwner = self
                        rollbackOwnership = { [weak self] response in
                            guard let self, Self.isErrorEnvelope(response),
                                  Self.permissionOwner === self else { return }
                            Self.permissionOwner = nil
                        }
                    } else {
                        if let owner = Self.permissionOwner, owner !== self {
                            result(#"{"success":true}"#)
                            return
                        }
                        Self.permissionOwner = nil
                    }
                }
            case "set_url_opener_enabled":
                if let enabled = Self.boolFlag(named: "enabled", from: json) {
                    if enabled {
                        Self.urlOpenerOwner = self
                        rollbackOwnership = { [weak self] response in
                            guard let self, Self.isErrorEnvelope(response),
                                  Self.urlOpenerOwner === self else { return }
                            Self.urlOpenerOwner = nil
                        }
                    } else {
                        if let owner = Self.urlOpenerOwner, owner !== self {
                            result(#"{"success":true}"#)
                            return
                        }
                        Self.urlOpenerOwner = nil
                    }
                }
            case "set_identity_token_provider_enabled":
                if let enabled = Self.boolFlag(named: "enabled", from: json) {
                    if enabled {
                        Self.identityTokenProviderOwner = self
                        rollbackOwnership = { [weak self] response in
                            guard let self, Self.isErrorEnvelope(response),
                                  Self.identityTokenProviderOwner === self else { return }
                            Self.identityTokenProviderOwner = nil
                        }
                    } else {
                        if let owner = Self.identityTokenProviderOwner, owner !== self {
                            result(#"{"success":true}"#)
                            return
                        }
                        Self.identityTokenProviderOwner = nil
                    }
                }
            default:
                break
            }
            let onResponse = rollbackOwnership
            let isUIMethod = Self.uiMethods.contains(method)
            Task { @MainActor in
                let response = isUIMethod
                    ? await AppActorUIPlugin.shared.execute(method: method, withJson: json)
                    : await AppActorPlugin.shared.execute(method: method, withJson: json)
                DispatchQueue.main.async {
                    onResponse?(response)
                    result(response)
                }
            }
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
        // The engine calls this from its dealloc, on whichever thread drops the last reference.
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.detach() }
            return
        }
        detach()
    }

    private func detach() {
        Self.engines.removeAll { $0 === self }
        Self.actionOwners = Self.actionOwners.filter { $0.value !== self }
        if Self.permissionOwner === self { Self.permissionOwner = nil }
        if Self.urlOpenerOwner === self { Self.urlOpenerOwner = nil }
        if Self.identityTokenProviderOwner === self {
            Self.identityTokenProviderOwner = nil
            Task { @MainActor in
                guard Self.identityTokenProviderOwner == nil else { return }
                _ = await AppActorPlugin.shared.execute(
                    method: "set_identity_token_provider_enabled",
                    withJson: #"{"enabled":false}"#
                )
            }
        }
        guard Self.engines.isEmpty else { return }
        MainActor.assumeIsolated {
            AppActorPlugin.shared.stopEventListening()
        }
        if AppActorPlugin.shared.delegate === Self.eventRelay {
            AppActorPlugin.shared.delegate = nil
        }
        if AppActorUIPlugin.shared.delegate === Self.eventRelay {
            AppActorUIPlugin.shared.delegate = nil
        }
    }

    private static func jsonObject(from json: String) -> [String: Any]? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }

    private static func trimmedActionName(from json: String) -> String? {
        guard let name = jsonObject(from: json)?["name"] as? String else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func boolFlag(named key: String, from json: String) -> Bool? {
        guard let value = jsonObject(from: json)?[key] as? NSNumber,
              CFGetTypeID(value) == CFBooleanGetTypeID() else {
            return nil
        }
        return value.boolValue
    }

    private static func isErrorEnvelope(_ response: String) -> Bool {
        guard let error = jsonObject(from: response)?["error"] else { return false }
        return !(error is NSNull)
    }

    private static func deliver(_ name: String, _ json: String) {
        let event = ["name": name, "json": json]
        switch name {
        case "screen_action_requested":
            guard let actionName = trimmedActionName(from: json),
                  let owner = actionOwners[actionName],
                  owner.receivesEvents else { return }
            owner.channel?.invokeMethod("event", arguments: event)
        case "screen_permission_requested":
            guard let owner = permissionOwner, owner.receivesEvents else { return }
            owner.channel?.invokeMethod("event", arguments: event)
        case "screen_url_open_requested":
            guard let owner = urlOpenerOwner, owner.receivesEvents else { return }
            owner.channel?.invokeMethod("event", arguments: event)
        case "identity_token_requested":
            guard let owner = identityTokenProviderOwner, owner.receivesEvents else { return }
            owner.channel?.invokeMethod("event", arguments: event)
        default:
            for engine in engines where engine.receivesEvents {
                engine.channel?.invokeMethod("event", arguments: event)
            }
        }
    }

    private final class EventRelay: NSObject, AppActorPluginDelegate, AppActorUIPluginDelegate {
        func appActorPlugin(
            _ plugin: AppActorPlugin,
            didReceiveEvent eventName: String,
            withJson jsonString: String
        ) {
            DispatchQueue.main.async {
                AppActorFlutterPlugin.deliver(eventName, jsonString)
            }
        }

        func appActorUIPlugin(
            _ plugin: AppActorUIPlugin,
            didReceiveEvent eventName: String,
            withJson jsonString: String
        ) {
            DispatchQueue.main.async {
                AppActorFlutterPlugin.deliver(eventName, jsonString)
            }
        }
    }
}
