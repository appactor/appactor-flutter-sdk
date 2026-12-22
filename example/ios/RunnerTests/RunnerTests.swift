import Flutter
import UIKit
import XCTest

@testable import appactor_flutter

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
      "set_integration_identifier",
      "update_attribution",
      "set_push_token",
      "collect_iab_tcf_consent",
      "collect_attribution_from_url",
      "collect_device_identifiers",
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
}
