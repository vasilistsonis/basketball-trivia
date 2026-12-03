import UIKit

/// Presents the system share sheet for the final score.
@MainActor
final class ShareSheet {
  enum Outcome: String {
    case shared
    case cancelled
  }

  struct Failure: Error {
    let code: String
    let message: String
  }

  private let flutterViewController: () -> UIViewController?
  /// The sheet on screen or about to be: UIActivityViewController delays its
  /// own presentation while it loads, so `presentingViewController` is not
  /// set yet. Weak, so a sheet that goes away unreported frees the slot.
  private weak var activeSheet: UIActivityViewController?

  /// - Parameter flutterViewController: the view controller showing Flutter
  ///   content; share origins are in its view's coordinates.
  init(flutterViewController: @escaping () -> UIViewController?) {
    self.flutterViewController = flutterViewController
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
      let anchor = flutterViewController()?.viewIfLoaded ?? presenter.viewIfLoaded
    else {
      return completion(.failure(Failure(code: "unavailable", message: "Nothing to present the share sheet from.")))
    }

    let sheet = UIActivityViewController(
      activityItems: [ShareText(text: text, subject: subject)], applicationActivities: nil)
    // On iPad the sheet is a popover, and UIKit throws if a popover has no anchor.
    if let popover = sheet.popoverPresentationController {
      popover.sourceView = anchor
      if let origin {
        popover.sourceRect = origin
      } else {
        popover.sourceRect = CGRect(x: anchor.bounds.midX, y: anchor.bounds.midY, width: 0, height: 0)
        popover.permittedArrowDirections = []
      }
    }

    var finished = false
    sheet.completionWithItemsHandler = { [weak self] _, completed, _, error in
      // Some activities report again when the sheet itself is dismissed.
      guard !finished else { return }
      finished = true
      self?.activeSheet = nil
      if let error {
        completion(.failure(Failure(code: "share-failed", message: error.localizedDescription)))
      } else {
        completion(.success(completed ? .shared : .cancelled))
      }
    }
    activeSheet = sheet
    presenter.present(sheet, animated: true)
  }

  /// The controller on top of the Flutter view's window: a sheet can only be
  /// presented from one that is not already presenting something. Under the
  /// UIScene lifecycle the window belongs to a scene, so it is found through
  /// the Flutter view, or the foreground scene's key window as a fallback.
  private func topmostViewController() -> UIViewController? {
    let window = flutterViewController()?.viewIfLoaded?.window ?? Self.foregroundKeyWindow()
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

/// The shared text, with a subject line for the activities that show one.
private final class ShareText: NSObject, UIActivityItemSource {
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
