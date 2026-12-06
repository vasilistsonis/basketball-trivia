import Flutter
import UIKit
import XCTest

@testable import Runner

/// The method channel's dispatch: every call Dart makes gets exactly one
/// reply, and a call Swift cannot serve fails loudly instead of silently.
/// test/native/native_parity_test.dart checks that the names below are the
/// ones lib/native sends.
@MainActor
final class HoopsNativePluginTests: XCTestCase {
  // MARK: haptic

  func testEveryHapticKindIsPlayed() {
    let plugin = Self.plugin()
    XCTAssertEqual(
      Set(HapticFeedback.Kind.allCases.map(\.rawValue)), ["select", "correct", "wrong", "final"])
    for kind in HapticFeedback.Kind.allCases {
      Self.assertSucceeds(Self.call(plugin, "haptic", kind.rawValue), kind.rawValue)
    }
  }

  func testAnUnknownHapticIsInvalid() {
    let plugin = Self.plugin()
    for arguments: Any? in ["boom", "Select", NSNumber(value: 1), nil] {
      Self.assertInvalidArguments(Self.call(plugin, "haptic", arguments), "haptic")
    }
  }

  // MARK: playSound and stopSounds

  func testEverySoundIsPlayed() {
    let plugin = Self.plugin()
    XCTAssertEqual(
      Set(SoundEngine.Effect.allCases.map(\.rawValue)),
      ["intro", "open", "correct", "wrong", "powerUp", "final", "finalTie"])
    for effect in SoundEngine.Effect.allCases {
      Self.assertSucceeds(Self.call(plugin, "playSound", effect.rawValue), effect.rawValue)
    }
  }

  func testAnUnknownSoundIsInvalid() {
    let plugin = Self.plugin()
    for arguments: Any? in ["boing", "finalBuzzer", NSNumber(value: 0), nil] {
      Self.assertInvalidArguments(Self.call(plugin, "playSound", arguments), "playSound")
    }
  }

  func testStopSoundsSucceeds() {
    Self.assertSucceeds(Self.call(Self.plugin(), "stopSounds"), "stopSounds")
  }

  // MARK: share

  func testShareRepliesWithTheSheetsOutcome() throws {
    let host = try TestWindow()
    defer { host.close() }
    let shareSheet = ShareSheet { host.root }
    let plugin = Self.plugin(shareSheet: shareSheet)
    var replies: [Any?] = []

    plugin.handle(
      FlutterMethodCall(
        methodName: "share",
        arguments: [
          "text": "Splash 12 — 9 Brick", "subject": "Hoops Trivia · Final score",
          "origin": Self.origin(x: 10, y: 20, width: 300, height: 44),
        ] as [String: Any])
    ) { replies.append($0) }
    let sheet = try XCTUnwrap(shareSheet.activeSheet)
    XCTAssertTrue(replies.isEmpty, "The reply waits for the sheet to go away.")
    XCTAssertTrue(waitUntil { sheet.view.window != nil && !sheet.isBeingPresented })
    sheet.dismiss(animated: false)

    XCTAssertTrue(waitUntil { !replies.isEmpty })
    XCTAssertEqual(replies.count, 1)
    XCTAssertEqual(replies.first as? String, "cancelled")
  }

  func testShareReportsAFailureAsAFlutterError() {
    // Nothing to present from: the sheet fails with "unavailable".
    let replies = Self.call(
      Self.plugin(), "share", ["text": "Splash 12 — 9 Brick", "subject": "Hoops Trivia · Final score"])

    XCTAssertEqual(replies.count, 1)
    let error = replies.first.flatMap { $0 as? FlutterError }
    XCTAssertEqual(error?.code, "unavailable")
    XCTAssertEqual(error?.message, "Nothing to present the share sheet from.")
  }

  func testShareWithBadArgumentsIsInvalid() {
    let plugin = Self.plugin()
    let subject = "Hoops Trivia · Final score"
    let invalid: [Any?] = [
      nil,
      "Splash 12 — 9 Brick",
      ["subject": subject],
      ["text": "", "subject": subject],
      ["text": "Splash 12 — 9 Brick"],
      ["text": "Splash 12 — 9 Brick", "subject": NSNumber(value: 1)] as [String: Any],
      ["text": "Splash 12 — 9 Brick", "subject": subject, "origin": "bottom"],
      ["text": "Splash 12 — 9 Brick", "subject": subject, "origin": NSNull()] as [String: Any],
      [
        "text": "Splash 12 — 9 Brick", "subject": subject,
        "origin": Self.origin(x: .nan, y: 0, width: 10, height: 10),
      ] as [String: Any],
    ]
    for arguments in invalid {
      Self.assertInvalidArguments(Self.call(plugin, "share", arguments), "share")
    }
  }

  // MARK: openUrl

  func testOpenUrlOpensAnHttpsLinkAndRepliesTrue() {
    let opener = URLOpenerSpy(opens: true)
    let plugin = Self.plugin(openURL: opener.open)

    let replies = Self.call(plugin, "openUrl", "https://hoopstrivia.com/privacy.html")

    XCTAssertEqual(opener.opened, [URL(string: "https://hoopstrivia.com/privacy.html")!])
    XCTAssertEqual(replies.count, 1)
    XCTAssertEqual(replies.first as? Bool, true)
  }

  func testOpenUrlRepliesFalseWhenTheLinkDoesNotOpen() {
    let opener = URLOpenerSpy(opens: false)
    let plugin = Self.plugin(openURL: opener.open)

    let replies = Self.call(plugin, "openUrl", "https://hoopstrivia.com/privacy.html")

    XCTAssertEqual(opener.opened.count, 1)
    XCTAssertEqual(replies.count, 1)
    XCTAssertEqual(replies.first as? Bool, false)
  }

  func testOpenUrlWaitsForTheOpenerBeforeReplying() {
    var finish: (@MainActor @Sendable (Bool) -> Void)?
    let plugin = Self.plugin(openURL: { _, completion in finish = completion })
    var replies: [Any?] = []

    plugin.handle(
      FlutterMethodCall(methodName: "openUrl", arguments: "https://hoopstrivia.com/privacy.html")
    ) { replies.append($0) }
    XCTAssertTrue(replies.isEmpty, "The reply waits for iOS to open the link.")
    finish?(true)

    XCTAssertEqual(replies.count, 1)
    XCTAssertEqual(replies.first as? Bool, true)
  }

  func testOpenUrlRejectsAnythingButAnAbsoluteHttpsLink() {
    let opener = URLOpenerSpy(opens: true)
    let plugin = Self.plugin(openURL: opener.open)
    let invalid: [Any?] = [
      "http://hoopstrivia.com/privacy.html",
      "javascript:alert(1)",
      "privacy.html",
      "/privacy.html",
      "//hoopstrivia.com/privacy.html",
      "https:///privacy.html",
      "https://",
      "mailto:privacy@hoopstrivia.com",
      "",
      NSNumber(value: 1),
      ["url": "https://hoopstrivia.com/privacy.html"],
      nil,
    ]
    for arguments in invalid {
      Self.assertInvalidArguments(Self.call(plugin, "openUrl", arguments), "openUrl")
    }
    XCTAssertEqual(opener.opened, [], "Nothing opens.")
  }

  func testAWebLinkIsAnAbsoluteHttpsUrlWithAHost() {
    XCTAssertEqual(
      HoopsNativePlugin.webURL(from: "https://hoopstrivia.com/privacy.html"),
      URL(string: "https://hoopstrivia.com/privacy.html"))
    // Schemes are case-insensitive.
    XCTAssertEqual(
      HoopsNativePlugin.webURL(from: "HTTPS://hoopstrivia.com/"),
      URL(string: "HTTPS://hoopstrivia.com/"))
    for text in ["http://hoopstrivia.com", "ftp://hoopstrivia.com", "https:privacy.html", " "] {
      XCTAssertNil(HoopsNativePlugin.webURL(from: text), text)
    }
  }

  // MARK: Unknown methods

  func testAnUnknownMethodIsNotImplemented() {
    for method in ["vibrate", "Haptic", "shareAnchor", ""] {
      let replies = Self.call(Self.plugin(), method, nil)
      XCTAssertEqual(replies.count, 1, method)
      XCTAssertIdentical(replies.first as AnyObject?, FlutterMethodNotImplemented, method)
    }
  }

  // MARK: Share origins

  func testAnOriginIsReadInLogicalPixels() {
    XCTAssertEqual(
      HoopsNativePlugin.rect(from: Self.origin(x: 86, y: 1246.5, width: 860, height: 52)),
      CGRect(x: 86, y: 1246.5, width: 860, height: 52))
    // The standard codec may hand whole numbers over as integers.
    XCTAssertEqual(
      HoopsNativePlugin.rect(from: [
        "x": NSNumber(value: 10), "y": NSNumber(value: 20),
        "width": NSNumber(value: 300), "height": NSNumber(value: 44),
      ]),
      CGRect(x: 10, y: 20, width: 300, height: 44))
    // A button scrolled partly off screen, or one with no size yet.
    XCTAssertEqual(
      HoopsNativePlugin.rect(from: Self.origin(x: -12, y: -4, width: 0, height: 0)),
      CGRect(x: -12, y: -4, width: 0, height: 0))
  }

  func testAMalformedOriginIsRejected() {
    let malformed: [Any] = [
      Self.origin(x: .nan, y: 0, width: 10, height: 10),
      Self.origin(x: 0, y: .nan, width: 10, height: 10),
      Self.origin(x: 0, y: 0, width: .infinity, height: 10),
      Self.origin(x: 0, y: 0, width: 10, height: -.infinity),
      Self.origin(x: 0, y: 0, width: -1, height: 10),
      Self.origin(x: 0, y: 0, width: 10, height: -0.5),
      ["x": NSNumber(value: 0), "y": NSNumber(value: 0), "width": NSNumber(value: 10)],
      ["x": "0", "y": "0", "width": "10", "height": "10"],
      [NSNumber(value: 0), NSNumber(value: 0), NSNumber(value: 10), NSNumber(value: 10)],
      "0,0,10,10",
      NSNull(),
    ]
    for value in malformed {
      XCTAssertNil(HoopsNativePlugin.rect(from: value), "\(value)")
    }
  }

  // MARK: Helpers

  /// A plugin with no window to present from, no sounds to play and no
  /// browser: a link it is asked to open fails the test unless `openURL`
  /// stands in for iOS.
  private static func plugin(
    shareSheet: ShareSheet? = nil,
    openURL: @escaping HoopsNativePlugin.URLOpener = { url, _ in
      XCTFail("Opened \(url)")
    }
  ) -> HoopsNativePlugin {
    HoopsNativePlugin(
      haptics: HapticFeedback(),
      shareSheet: shareSheet ?? ShareSheet(flutterViewController: { nil }, keyWindow: { nil }),
      sound: SoundEngine { _ in nil }, network: NetworkMonitor(), openURL: openURL)
  }

  /// Sends a call the way the method channel does and returns every reply
  /// that arrived by the time `handle` returned.
  private static func call(_ plugin: HoopsNativePlugin, _ method: String, _ arguments: Any? = nil)
    -> [Any?]
  {
    var replies: [Any?] = []
    plugin.handle(FlutterMethodCall(methodName: method, arguments: arguments)) {
      replies.append($0)
    }
    return replies
  }

  /// An origin as the standard codec delivers one: doubles as NSNumbers.
  private static func origin(x: Double, y: Double, width: Double, height: Double) -> [String: Any] {
    [
      "x": NSNumber(value: x), "y": NSNumber(value: y),
      "width": NSNumber(value: width), "height": NSNumber(value: height),
    ]
  }

  private static func assertSucceeds(
    _ replies: [Any?], _ label: String, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertEqual(replies.count, 1, label, file: file, line: line)
    if let reply = replies.first {
      XCTAssertNil(reply, "\(label) replied \(String(describing: reply))", file: file, line: line)
    }
  }

  private static func assertInvalidArguments(
    _ replies: [Any?], _ method: String, file: StaticString = #filePath, line: UInt = #line
  ) {
    XCTAssertEqual(replies.count, 1, method, file: file, line: line)
    let error = replies.first.flatMap { $0 as? FlutterError }
    XCTAssertEqual(error?.code, "invalid-arguments", file: file, line: line)
    XCTAssertEqual(error?.message, "Invalid arguments for \(method)", file: file, line: line)
  }
}

/// Stands in for `UIApplication.shared.open`: records every URL it is asked
/// to open and reports `opens` straight away.
@MainActor
private final class URLOpenerSpy {
  private let opens: Bool
  private(set) var opened: [URL] = []

  init(opens: Bool) {
    self.opens = opens
  }

  func open(_ url: URL, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
    opened.append(url)
    completion(opens)
  }
}
