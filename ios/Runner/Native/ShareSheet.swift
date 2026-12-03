import UIKit

/// Presents the system share sheet for the final score.
///
/// On iPad the sheet is a popover whose arrow points at the Share button.
/// Flutter measures the button for one size of the screen, so the sheet is
/// also the popover's delegate: when the screen changes size under an open
/// sheet (a rotation, or a window resize on iPad), the button moves and the
/// popover moves to the centre without an arrow, as the web app's share
/// sheet always sat, rather than point at where the button used to be.
@MainActor
final class ShareSheet: NSObject, UIPopoverPresentationControllerDelegate {
  enum Outcome: String {
    case shared
    case cancelled
  }

  struct Failure: Error, Equatable {
    let code: String
    let message: String
  }

  private let flutterViewController: () -> UIViewController?
  private let keyWindow: () -> UIWindow?
  /// The sheet on screen or about to be: UIActivityViewController delays its
  /// own presentation while it loads, so `presentingViewController` is not
  /// set yet. Weak, so a sheet that goes away unreported frees the slot.
  private(set) weak var activeSheet: UIActivityViewController?
  /// The size of the popover's source view when Flutter measured the Share
  /// button, while the arrow points at it; `nil` while the popover is
  /// centred.
  private var anchorMeasuredAt: CGSize?

  /// - Parameters:
  ///   - flutterViewController: the view controller showing Flutter
  ///     content; share origins are in its view's coordinates.
  ///   - keyWindow: the window to present from when there is no Flutter
  ///     view; the foreground scene's key window by default.
  init(
    flutterViewController: @escaping () -> UIViewController?,
    keyWindow: (() -> UIWindow?)? = nil
  ) {
    self.flutterViewController = flutterViewController
    self.keyWindow = keyWindow ?? { ShareSheet.foregroundKeyWindow() }
  }

  /// Shares `text` with `subject` as the subject line for activities that
  /// use one, such as Mail. On iPad the sheet is a popover anchored to
  /// `origin`, or centred without an arrow when there is none.
  ///
  /// `completion` is called exactly once, when the sheet goes away.
  func present(
    text: String, subject: String, from origin: CGRect?,
    completion: @escaping (Result<Outcome, Failure>) -> Void
  ) {
    if activeSheet != nil {
      return completion(.failure(Failure(code: "busy", message: "The share sheet is already open.")))
    }
    guard let presenter = topmostViewController(),
      // UIKit refuses to present from a view outside a window, with no more
      // than a console warning.
      presenter.viewIfLoaded?.window != nil,
      let anchor = flutterViewController()?.viewIfLoaded ?? presenter.viewIfLoaded
    else {
      return completion(.failure(Failure(code: "unavailable", message: "Nothing to present the share sheet from.")))
    }

    let sheet = UIActivityViewController(
      activityItems: [ShareText(text: text, subject: subject)], applicationActivities: nil)
    // On iPad the sheet is a popover, and UIKit throws if a popover has no anchor.
    if let popover = sheet.popoverPresentationController {
      self.anchor(popover, to: origin, in: anchor)
    }

    // The sheet owns the reply: should UIKit drop the sheet without ever
    // showing it, the reply goes out as the sheet is freed rather than never.
    let reply = ShareReply(completion)
    sheet.completionWithItemsHandler = { [weak self] _, completed, _, error in
      // Some activities report again when the sheet itself is dismissed.
      guard reply.isPending else { return }
      self?.activeSheet = nil
      if let error {
        reply(.failure(Failure(code: "share-failed", message: error.localizedDescription)))
      } else {
        reply(.success(completed ? .shared : .cancelled))
      }
    }
    activeSheet = sheet
    presenter.present(sheet, animated: true)
  }

  /// Anchors `popover` in `view`: its arrow points at `origin`, which is in
  /// `view`'s coordinates, or, without one, it sits at the centre of
  /// `view` without an arrow.
  func anchor(_ popover: UIPopoverPresentationController, to origin: CGRect?, in view: UIView) {
    popover.sourceView = view
    popover.delegate = self
    if let origin {
      popover.sourceRect = origin
      popover.permittedArrowDirections = .any
      anchorMeasuredAt = view.bounds.size
    } else {
      centre(popover, in: view.bounds)
    }
  }

  // MARK: UIPopoverPresentationControllerDelegate

  /// UIKit asks here before it moves the popover because its source view
  /// changed size. Flutter lays the screen out again for the new size, so
  /// the Share button's old bounds no longer mark it: from then on the
  /// popover sits at the centre without an arrow.
  func popoverPresentationController(
    _ popover: UIPopoverPresentationController,
    willRepositionPopoverTo rect: UnsafeMutablePointer<CGRect>,
    in view: AutoreleasingUnsafeMutablePointer<UIView>
  ) {
    let bounds = view.pointee.bounds
    if anchorMeasuredAt == bounds.size { return }
    centre(popover, in: bounds)
    rect.pointee = popover.sourceRect
    // UIKit may already have placed the popover for this size, near the
    // old anchor: lay it out again around the new one.
    popover.containerView?.setNeedsLayout()
  }

  private func centre(_ popover: UIPopoverPresentationController, in bounds: CGRect) {
    popover.sourceRect = CGRect(x: bounds.midX, y: bounds.midY, width: 0, height: 0)
    popover.permittedArrowDirections = []
    anchorMeasuredAt = nil
  }

  // MARK: Presenter

  /// The controller on top of the Flutter view's window: a sheet can only be
  /// presented from one that is not already presenting something. Under the
  /// UIScene lifecycle the window belongs to a scene, so it is found through
  /// the Flutter view, or the foreground scene's key window as a fallback.
  private func topmostViewController() -> UIViewController? {
    let window = flutterViewController()?.viewIfLoaded?.window ?? keyWindow()
    var top = window?.rootViewController
    while let presented = top?.presentedViewController, !presented.isBeingDismissed {
      top = presented
    }
    return top
  }

  private static func foregroundKeyWindow() -> UIWindow? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    return scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first
  }
}

/// Answers one share request exactly once: with the sheet's outcome, or with
/// "unavailable" if it is freed before it has one, so Dart is never left
/// waiting on a sheet that never appeared.
final class ShareReply {
  typealias Completion = (Result<ShareSheet.Outcome, ShareSheet.Failure>) -> Void

  private var completion: Completion?

  init(_ completion: @escaping Completion) {
    self.completion = completion
  }

  /// Whether the request is still waiting for its answer.
  var isPending: Bool { completion != nil }

  func callAsFunction(_ result: Result<ShareSheet.Outcome, ShareSheet.Failure>) {
    let completion = self.completion
    self.completion = nil
    completion?(result)
  }

  deinit {
    guard let completion else { return }
    let failure = ShareSheet.Failure(code: "unavailable", message: "The share sheet could not be shown.")
    // Flutter replies have to go out on the main thread.
    if Thread.isMainThread {
      completion(.failure(failure))
    } else {
      DispatchQueue.main.async { completion(.failure(failure)) }
    }
  }
}

/// The shared text, with a subject line for the activities that show one.
final class ShareText: NSObject, UIActivityItemSource {
  private let text: String
  private let subject: String

  init(text: String, subject: String) {
    self.text = text
    self.subject = subject
  }

  func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any {
    text
  }

  func activityViewController(
    _ controller: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?
  ) -> Any? {
    text
  }

  func activityViewController(
    _ controller: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?
  ) -> String {
    subject
  }
}
