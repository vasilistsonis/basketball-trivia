import Flutter
import UIKit

/// The app's own platform layer: haptics, the share sheet, sound effects and
/// connectivity, on the channels lib/native/native_bridge.dart talks to.
///
/// Flutter delivers method calls and stream callbacks on the main thread,
/// which is where UIKit work has to happen.
@MainActor
final class HoopsNativePlugin: NSObject, @preconcurrency FlutterPlugin {
  private static let methodChannelName = "hoops_trivia/native"
  private static let connectivityChannelName = "hoops_trivia/connectivity"

  private let haptics: HapticFeedback
  private let shareSheet: ShareSheet
  private let sound: SoundEngine
  private let network: NetworkMonitor

  static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = HoopsNativePlugin(
      haptics: HapticFeedback(),
      // The registrar's view controller is the FlutterViewController, whose
      // view spans the window: Flutter's global logical coordinates are its
      // points.
      shareSheet: ShareSheet { [weak registrar] in registrar?.viewController },
      sound: SoundEngine { asset in
        Bundle.main.url(forResource: registrar.lookupKey(forAsset: asset), withExtension: nil)
      },
      network: NetworkMonitor())
    let methods = FlutterMethodChannel(
      name: methodChannelName, binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(plugin, channel: methods)
    let connectivity = FlutterEventChannel(
      name: connectivityChannelName, binaryMessenger: registrar.messenger())
    connectivity.setStreamHandler(plugin.network)
  }

  init(
    haptics: HapticFeedback, shareSheet: ShareSheet, sound: SoundEngine, network: NetworkMonitor
  ) {
    self.haptics = haptics
    self.shareSheet = shareSheet
    self.sound = sound
    self.network = network
    super.init()
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "haptic":
      guard let name = call.arguments as? String, let kind = HapticFeedback.Kind(rawValue: name)
      else { return result(Self.invalidArguments(call)) }
      haptics.play(kind)
      result(nil)

    case "share":
      guard let arguments = call.arguments as? [String: Any],
        let text = arguments["text"] as? String, !text.isEmpty,
        let subject = arguments["subject"] as? String
      else { return result(Self.invalidArguments(call)) }
      var origin: CGRect?
      if let value = arguments["origin"] {
        guard let rect = Self.rect(from: value) else { return result(Self.invalidArguments(call)) }
        origin = rect
      }
      shareSheet.present(text: text, subject: subject, from: origin) { outcome in
        switch outcome {
        case .success(let outcome):
          result(outcome.rawValue)
        case .failure(let failure):
          result(FlutterError(code: failure.code, message: failure.message, details: nil))
        }
      }

    case "playSound":
      guard let name = call.arguments as? String, let effect = SoundEngine.Effect(rawValue: name)
      else { return result(Self.invalidArguments(call)) }
      sound.play(effect)
      result(nil)

    case "stopSounds":
      sound.stopAll()
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func invalidArguments(_ call: FlutterMethodCall) -> FlutterError {
    FlutterError(
      code: "invalid-arguments",
      message: "Invalid arguments for \(call.method)",
      details: call.arguments.map { String(describing: $0) })
  }

  /// Reads a share origin, `{x, y, width, height}` in logical pixels, or
  /// `nil` if it is not one.
  static func rect(from value: Any) -> CGRect? {
    guard let fields = value as? [String: Any],
      let x = fields["x"] as? Double, let y = fields["y"] as? Double,
      let width = fields["width"] as? Double, let height = fields["height"] as? Double,
      [x, y, width, height].allSatisfy(\.isFinite), width >= 0, height >= 0
    else { return nil }
    return CGRect(x: x, y: y, width: width, height: height)
  }
}
