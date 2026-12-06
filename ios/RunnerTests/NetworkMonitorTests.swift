import Flutter
import XCTest

@testable import Runner

/// The connectivity stream lib/native/connectivity.dart listens to.
@MainActor
final class NetworkMonitorTests: XCTestCase {
  func testAListenerHearsTheStatusOnTheMainThread() {
    let monitor = NetworkMonitor()
    var events: [Any?] = []
    var allOnMain = true

    let error = monitor.onListen(withArguments: nil) { event in
      allOnMain = allOnMain && Thread.isMainThread
      events.append(event)
    }

    XCTAssertNil(error)
    XCTAssertTrue(waitUntil { !events.isEmpty }, "No status within 10 s")
    XCTAssertTrue(allOnMain, "Flutter event sinks must be called on the main thread")
    XCTAssertTrue(events.allSatisfy { $0 is Bool }, "\(events)")
  }

  func testTheNextListenerHearsTheCurrentStatusAtOnce() {
    let monitor = NetworkMonitor()
    var first: [Any?] = []
    _ = monitor.onListen(withArguments: nil) { first.append($0) }
    XCTAssertTrue(waitUntil { !first.isEmpty })
    XCTAssertNil(monitor.onCancel(withArguments: nil))

    var second: [Any?] = []
    _ = monitor.onListen(withArguments: nil) { second.append($0) }

    // Synchronously, before any new path update.
    XCTAssertEqual(second.count, 1)
    XCTAssertEqual(second.first as? Bool, first.last as? Bool)
  }
}
