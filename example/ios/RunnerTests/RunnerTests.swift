import Flutter
import UIKit
import XCTest

@testable import AppActorFlutter

class RunnerTests: XCTestCase {

  func testExecuteWithValidArgs() {
    let plugin = AppActorFlutterPlugin()
    let call = FlutterMethodCall(
      methodName: "execute",
      arguments: ["method": "get_sdk_version", "json": "{}"]
    )

    let resultExpectation = expectation(description: "result block must be called.")
    plugin.handle(call) { result in
      XCTAssertFalse((result as AnyObject?) === FlutterMethodNotImplemented)
      resultExpectation.fulfill()
    }
    waitForExpectations(timeout: 5)
  }

  func testUnknownMethodReturnsNotImplemented() {
    let plugin = AppActorFlutterPlugin()
    let call = FlutterMethodCall(methodName: "getPlatformVersion", arguments: [])

    let resultExpectation = expectation(description: "result block must be called.")
    plugin.handle(call) { result in
      XCTAssertTrue((result as AnyObject?) === FlutterMethodNotImplemented)
      resultExpectation.fulfill()
    }
    waitForExpectations(timeout: 1)
  }

  func testExecuteMissingMethodArg() {
    let plugin = AppActorFlutterPlugin()
    let call = FlutterMethodCall(methodName: "execute", arguments: ["json": "{}"])

    let resultExpectation = expectation(description: "result block must be called.")
    plugin.handle(call) { result in
      XCTAssertTrue((result as AnyObject?) === FlutterMethodNotImplemented)
      resultExpectation.fulfill()
    }
    waitForExpectations(timeout: 1)
  }

  func testRemovedIntegrationCommandsReturnUnknownMethodError() throws {
    let plugin = AppActorFlutterPlugin()
    let removedMethods = [
      "update_attribution",
      "set_push_token",
      "collect_iab_tcf_consent",
      "collect_attribution_from_url",
      "set_ad_consent",
      "enable_install_referrer",
    ]

    for method in removedMethods {
      let call = FlutterMethodCall(
        methodName: "execute",
        arguments: ["method": method, "json": "{}"]
      )
      let done = expectation(description: "removed method \(method) returns 1003")
      var responseString: String?
      plugin.handle(call) { result in
        responseString = result as? String
        done.fulfill()
      }
      wait(for: [done], timeout: 5)

      let json = try XCTUnwrap(responseString)
      let envelope = try XCTUnwrap(
        try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
      )
      let error = try XCTUnwrap(envelope["error"] as? [String: Any])
      XCTAssertEqual(error["code"] as? Int, 1003, "Expected 1003 for \(method)")
    }
  }

  func testAppleSearchAdsCommandsRemainRegistered() throws {
    let plugin = AppActorFlutterPlugin()
    for method in ["enable_apple_search_ads_tracking", "get_asa_diagnostics"] {
      let call = FlutterMethodCall(
        methodName: "execute",
        arguments: ["method": method, "json": "{}"]
      )
      let done = expectation(description: "ASA method \(method) remains registered")
      var responseString: String?
      plugin.handle(call) { result in
        responseString = result as? String
        done.fulfill()
      }
      wait(for: [done], timeout: 5)

      let json = try XCTUnwrap(responseString)
      let envelope = try XCTUnwrap(
        try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
      )
      let error = envelope["error"] as? [String: Any]
      XCTAssertNotEqual(error?["code"] as? Int, 1003, "\(method) must remain registered")
    }
  }

  func testIntegrationCommandsAreRegisteredAndValidateDisallowedKeys() throws {
    let plugin = AppActorFlutterPlugin()
    let resetDone = expectation(description: "reset clears host app configuration")
    plugin.handle(
      FlutterMethodCall(methodName: "execute", arguments: ["method": "reset", "json": "{}"])
    ) { result in
      XCTAssertFalse((result as AnyObject?) === FlutterMethodNotImplemented)
      resetDone.fulfill()
    }
    wait(for: [resetDone], timeout: 5)

    let calls: [(String, String)] = [
      ("set_integration_consent", #"{"purpose":"attribution","decision":"granted"}"#),
      ("set_integration_identifier", #"{"identifier":"appsflyer_id","value":"af123"}"#),
      ("set_integration_identifiers", #"{"identifiers":{"appsflyer_id":"af123"}}"#),
      ("clear_integration_identifier", #"{"identifier":"appsflyer_id"}"#),
      ("collect_device_identifiers", "{}"),
    ]

    for (method, payload) in calls {
      let call = FlutterMethodCall(
        methodName: "execute",
        arguments: ["method": method, "json": payload]
      )
      let done = expectation(description: "integration method \(method) dispatched")
      var responseString: String?
      plugin.handle(call) { result in
        responseString = result as? String
        done.fulfill()
      }
      wait(for: [done], timeout: 5)

      let json = try XCTUnwrap(responseString)
      let envelope = try XCTUnwrap(
        try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
      )
      let error = try XCTUnwrap(envelope["error"] as? [String: Any], "Expected error envelope for \(method)")
      XCTAssertNotEqual(error["code"] as? Int, 1003, "\(method) must be registered")
      XCTAssertEqual(error["code"] as? Int, 2001, "Expected 2001 unconfigured for \(method), got \(json)")
    }

    let disallowedPayloads = [
      #"{"identifier":"gps_adid","value":"123e4567-e89b-12d3-a456-426614174000"}"#,
      #"{"identifier":"meta_external_id","value":"srv_123"}"#,
    ]
    for payload in disallowedPayloads {
      let call = FlutterMethodCall(
        methodName: "execute",
        arguments: ["method": "set_integration_identifier", "json": payload]
      )
      let done = expectation(description: "disallowed identifier returns 1002")
      var responseString: String?
      plugin.handle(call) { result in
        responseString = result as? String
        done.fulfill()
      }
      wait(for: [done], timeout: 5)

      let json = try XCTUnwrap(responseString)
      let envelope = try XCTUnwrap(
        try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
      )
      let error = try XCTUnwrap(envelope["error"] as? [String: Any])
      XCTAssertEqual(error["code"] as? Int, 1002, "Expected 1002 for \(payload), got \(json)")
    }
  }
}
