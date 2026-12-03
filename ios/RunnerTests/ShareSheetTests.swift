import UIKit
import XCTest

@testable import Runner

/// The share sheet: one at a time, exactly one reply per request, and on
/// iPad a popover that points at the Share button only while the button is
/// where Flutter measured it.
@MainActor
final class ShareSheetTests: XCTestCase {
  /// The Share button on an iPad Pro 13-inch in portrait.
  private let portrait = CGSize(width: 1032, height: 1376)
  private let button = CGRect(x: 86, y: 1246, width: 860, height: 52)

  // MARK: Anchoring

  func testThePopoverPointsAtTheShareButton() {
    let share = ShareSheet { nil }
    let view = UIView(frame: CGRect(origin: .zero, size: portrait))
    let popover = Self.popover()

    share.anchor(popover, to: button, in: view)

    XCTAssertIdentical(popover.sourceView, view)
    XCTAssertIdentical(popover.delegate, share)
    XCTAssertEqual(popover.sourceRect, button)
    XCTAssertEqual(popover.permittedArrowDirections, .any)
  }

  func testWithoutAnOriginThePopoverIsCentredWithoutAnArrow() {
    let share = ShareSheet { nil }
    let view = UIView(frame: CGRect(origin: .zero, size: portrait))
    let popover = Self.popover()

    share.anchor(popover, to: nil, in: view)

    XCTAssertIdentical(popover.delegate, share)
    XCTAssertEqual(popover.sourceRect, CGRect(x: 516, y: 688, width: 0, height: 0))
    XCTAssertEqual(popover.permittedArrowDirections, [])
  }

  func testTheArrowStaysWhileTheScreenKeepsItsSize() {
    let share = ShareSheet { nil }
    let view = UIView(frame: CGRect(origin: .zero, size: portrait))
    let popover = Self.popover()
    share.anchor(popover, to: button, in: view)

    XCTAssertEqual(Self.reposition(popover, in: view), button)
    XCTAssertEqual(popover.sourceRect, button)
    XCTAssertEqual(popover.permittedArrowDirections, .any)
  }

  func testAfterARotationThePopoverMovesToTheCentreWithoutAnArrow() {
    let share = ShareSheet { nil }
    let view = UIView(frame: CGRect(origin: .zero, size: portrait))
    let popover = Self.popover()
    share.anchor(popover, to: button, in: view)

    // Landscape: the button has moved, and its old bounds lie below the view.
    view.frame.size = CGSize(width: 1376, height: 1032)
    let centre = CGRect(x: 688, y: 516, width: 0, height: 0)
    XCTAssertEqual(Self.reposition(popover, in: view), centre)
    XCTAssertEqual(popover.sourceRect, centre)
    XCTAssertEqual(popover.permittedArrowDirections, [])

    // Back in portrait the button's new bounds are still unknown: the
    // popover stays centred, in the view's new centre.
    view.frame.size = portrait
    XCTAssertEqual(Self.reposition(popover, in: view), CGRect(x: 516, y: 688, width: 0, height: 0))
    XCTAssertEqual(popover.permittedArrowDirections, [])
  }

  /// The whole path on screen: on iPad, an open sheet's popover leaves the
  /// button's old bounds for the centre when its window changes size.
  func testAnOpenPopoverMovesToTheCentreWhenTheWindowChangesSize() throws {
    try XCTSkipUnless(
      UIDevice.current.userInterfaceIdiom == .pad, "The share sheet is a popover only on iPad.")
    let host = try TestWindow()
    defer { host.close() }
    let share = ShareSheet { host.root }
    let size = host.view.bounds.size
    let origin = CGRect(x: 86, y: size.height - 130, width: size.width - 172, height: 52)
    var replies: [Result<ShareSheet.Outcome, ShareSheet.Failure>] = []

    share.present(text: "Final score", subject: "Hoops Trivia", from: origin) { replies.append($0) }
    let sheet = try XCTUnwrap(share.activeSheet)
    let popover = try XCTUnwrap(sheet.popoverPresentationController)
    XCTAssertTrue(waitUntil { sheet.view.window != nil && !sheet.isBeingPresented })
    let frame = { () -> CGRect in
      let shown = popover.presentedView ?? sheet.view!
      return shown.convert(shown.bounds, to: host.view)
    }
    // The arrow points down at the button.
    XCTAssertIdentical(popover.sourceView, host.view)
    XCTAssertEqual(popover.arrowDirection, .down)
    XCTAssertEqual(frame().maxY, origin.minY, accuracy: 1)
    XCTAssertEqual(frame().midX, origin.midX, accuracy: 1)

    // The button's old bounds now lie outside the window.
    host.window.frame = CGRect(x: 0, y: 0, width: size.width * 0.7, height: size.height * 0.6)
    let bounds = host.view.bounds
    XCTAssertLessThan(bounds.maxY, origin.minY)
    XCTAssertTrue(
      waitUntil(timeout: 5) {
        abs(frame().midX - bounds.midX) <= 1 && abs(frame().midY - bounds.midY) <= 1
      }, "The popover is not centred: \(frame()) in \(bounds)")
    // No arrow.
    XCTAssertEqual(popover.arrowDirection, [])
    XCTAssertEqual(popover.permittedArrowDirections, [])

    sheet.dismiss(animated: false)
    XCTAssertTrue(waitUntil { !replies.isEmpty })
    XCTAssertEqual(replies, [.success(.cancelled)])
  }

  // MARK: Replies

  func testASecondRequestWhileTheSheetIsOpenIsBusy() throws {
    let host = try TestWindow()
    defer { host.close() }
    let share = ShareSheet { host.root }
    var first: [Result<ShareSheet.Outcome, ShareSheet.Failure>] = []
    var second: [Result<ShareSheet.Outcome, ShareSheet.Failure>] = []

    share.present(text: "Final score", subject: "Hoops Trivia", from: nil) { first.append($0) }
    let sheet = try XCTUnwrap(share.activeSheet)
    share.present(text: "Again", subject: "Hoops Trivia", from: nil) { second.append($0) }

    // The second request is answered at once; the first sheet stays.
    XCTAssertEqual(
      second, [.failure(ShareSheet.Failure(code: "busy", message: "The share sheet is already open."))])
    XCTAssertIdentical(share.activeSheet, sheet)
    XCTAssertTrue(first.isEmpty)

    // Dismissing the first sheet answers it, once, and frees the slot.
    XCTAssertTrue(waitUntil { sheet.view.window != nil && !sheet.isBeingPresented })
    sheet.dismiss(animated: false)
    XCTAssertTrue(waitUntil { !first.isEmpty })
    _ = waitUntil(timeout: 0.5) { false }
    XCTAssertEqual(first, [.success(.cancelled)])
    XCTAssertEqual(second.count, 1)
    XCTAssertNil(share.activeSheet)
  }

  func testWithNothingToPresentFromTheRequestIsUnavailable() {
    let share = ShareSheet(flutterViewController: { nil }, keyWindow: { nil })
    var replies: [Result<ShareSheet.Outcome, ShareSheet.Failure>] = []

    share.present(text: "Final score", subject: "Hoops Trivia", from: nil) { replies.append($0) }

    XCTAssertEqual(
      replies,
      [.failure(ShareSheet.Failure(code: "unavailable", message: "Nothing to present the share sheet from."))])
    XCTAssertNil(share.activeSheet)
  }

  /// UIKit refuses to present from a view outside a window, with only a
  /// console warning: the sheet would never show, never report, and Dart
  /// would wait on "Opening share…" for good.
  func testAViewOutsideAWindowIsUnavailable() {
    let root = UIViewController()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    window.rootViewController = root
    root.loadViewIfNeeded()
    XCTAssertNil(root.view.window)
    let share = ShareSheet(flutterViewController: { nil }, keyWindow: { window })
    var replies: [Result<ShareSheet.Outcome, ShareSheet.Failure>] = []

    share.present(text: "Final score", subject: "Hoops Trivia", from: nil) { replies.append($0) }
    _ = waitUntil(timeout: 0.5) { false }

    XCTAssertEqual(
      replies,
      [.failure(ShareSheet.Failure(code: "unavailable", message: "Nothing to present the share sheet from."))])
    XCTAssertNil(share.activeSheet)
    XCTAssertNil(root.presentedViewController)
  }

  /// A sheet freed without reporting still answers its request, once.
  func testARequestIsAnsweredExactlyOnceEvenIfTheSheetIsFreedUnreported() {
    let unavailable = ShareSheet.Failure(code: "unavailable", message: "The share sheet could not be shown.")

    var dropped: [Result<ShareSheet.Outcome, ShareSheet.Failure>] = []
    var reply: ShareReply? = ShareReply { dropped.append($0) }
    XCTAssertEqual(reply?.isPending, true)
    reply = nil
    XCTAssertEqual(dropped, [.failure(unavailable)])

    var answered: [Result<ShareSheet.Outcome, ShareSheet.Failure>] = []
    var other: ShareReply? = ShareReply { answered.append($0) }
    other?(.success(.cancelled))
    XCTAssertEqual(other?.isPending, false)
    other?(.success(.shared))
    other = nil
    XCTAssertEqual(answered, [.success(.cancelled)])
  }

  func testTheSharedTextCarriesTheSubject() {
    let item = ShareText(text: "Splash 12 — 9 Brick", subject: "Hoops Trivia · Final score")
    let sheet = UIActivityViewController(activityItems: [item], applicationActivities: nil)

    XCTAssertEqual(item.activityViewControllerPlaceholderItem(sheet) as? String, "Splash 12 — 9 Brick")
    XCTAssertEqual(item.activityViewController(sheet, itemForActivityType: .mail) as? String, "Splash 12 — 9 Brick")
    XCTAssertEqual(item.activityViewController(sheet, subjectForActivityType: .mail), "Hoops Trivia · Final score")
  }

  // MARK: Helpers

  /// A popover presentation controller that is not on screen.
  private static func popover() -> UIPopoverPresentationController {
    let controller = UIViewController()
    controller.modalPresentationStyle = .popover
    return controller.popoverPresentationController!
  }

  /// Asks the popover's delegate where to go after `view` changed size, as
  /// UIKit does, and returns the rect it settles on.
  private static func reposition(_ popover: UIPopoverPresentationController, in view: UIView) -> CGRect {
    var rect = popover.sourceRect
    var target = view
    popover.delegate?.popoverPresentationController?(
      popover, willRepositionPopoverTo: &rect, in: &target)
    return rect
  }
}
