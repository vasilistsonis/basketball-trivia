import UIKit
import XCTest

/// Runs the main run loop until `condition` holds or `timeout` passes, and
/// returns whether it holds. UIKit presentations and Flutter channel replies
/// both complete on the main run loop.
@MainActor
func waitUntil(timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
  let deadline = Date().addingTimeInterval(timeout)
  while !condition(), Date() < deadline {
    RunLoop.main.run(until: Date().addingTimeInterval(0.02))
  }
  return condition()
}

/// A window of its own on the app's scene, so a test can present and resize
/// without touching the Flutter view the host app shows.
@MainActor
final class TestWindow {
  let window: UIWindow
  let root = UIViewController()

  init(file: StaticString = #filePath, line: UInt = #line) throws {
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
      "The host app has no window scene.", file: file, line: line)
    window = UIWindow(windowScene: scene)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.view.layoutIfNeeded()
  }

  var view: UIView { root.view }

  /// Dismisses whatever is presented and takes the window off screen.
  func close() {
    if root.presentedViewController != nil {
      root.dismiss(animated: false)
      _ = waitUntil(timeout: 5) { root.presentedViewController == nil }
    }
    window.isHidden = true
  }
}
