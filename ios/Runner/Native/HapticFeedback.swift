import UIKit

/// Taptic feedback for the moments that matter (picking an answer, the
/// verdict, the final buzzer) so they stay meaningful.
///
/// The generators are created once and re-prepared after every use, so the
/// Taptic Engine is already spun up when the next moment comes.
@MainActor
final class HapticFeedback {
  /// The kinds Dart asks for (`Haptics` in lib/native/haptics.dart).
  enum Kind: String, CaseIterable {
    case select
    case correct
    case wrong
    case finalBuzzer = "final"
  }

  private let selection = UISelectionFeedbackGenerator()
  private let notification = UINotificationFeedbackGenerator()
  private let impact = UIImpactFeedbackGenerator(style: .heavy)

  init() {
    selection.prepare()
    notification.prepare()
    impact.prepare()
  }

  func play(_ kind: Kind) {
    switch kind {
    case .select:
      selection.selectionChanged()
      selection.prepare()
    case .correct:
      notification.notificationOccurred(.success)
      notification.prepare()
    case .wrong:
      notification.notificationOccurred(.warning)
      notification.prepare()
    case .finalBuzzer:
      impact.impactOccurred()
      impact.prepare()
    }
  }
}
