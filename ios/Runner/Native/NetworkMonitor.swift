import Flutter
import Network

/// Streams whether the device has a usable network path, so the question
/// bank can skip refreshes offline and refresh again once back online.
///
/// Events are booleans, sent on the main thread as Flutter requires, and
/// only when the status changes; a new listener gets the current status
/// straight away.
@MainActor
final class NetworkMonitor: NSObject, @preconcurrency FlutterStreamHandler {
  private let monitor = NWPathMonitor()
  private let monitorQueue = DispatchQueue(label: "hoops-trivia.network", qos: .utility)
  private var isMonitoring = false
  private var isOnline: Bool?
  private var sink: FlutterEventSink?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = events
    if let isOnline { events(isOnline) }
    if !isMonitoring {
      isMonitoring = true
      monitor.pathUpdateHandler = { [weak self] path in
        // A path that has to bring a connection up first (VPN on demand, a
        // dormant cellular radio) still counts: a request would establish it.
        let online = path.status != .unsatisfied
        DispatchQueue.main.async { self?.update(online) }
      }
      monitor.start(queue: monitorQueue)
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    // The monitor keeps running, so the next listener hears the current
    // status at once.
    sink = nil
    return nil
  }

  private func update(_ online: Bool) {
    guard online != isOnline else { return }
    isOnline = online
    sink?(online)
  }

  deinit {
    monitor.cancel()
  }
}
