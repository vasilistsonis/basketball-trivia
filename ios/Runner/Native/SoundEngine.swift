import AVFoundation
import UIKit
import os

/// Plays the game's sound effects through one AVAudioEngine.
///
/// Every clip is decoded once at startup and converted to a single format,
/// so any voice in the small player pool can play any clip and effects mix
/// concurrently (a net swish over an arpeggio). The session is `.ambient`:
/// effects mix with the player's own music and respect the Ring/Silent
/// switch, as iOS expects of game sounds. Without working audio the engine
/// stays silent; it never throws.
///
/// All engine work happens on a private serial queue; the public methods
/// can be called from any thread.
final class SoundEngine {
  /// The effects Dart asks for (`Sfx` in lib/native/sfx.dart).
  enum Effect: String, CaseIterable {
    case intro
    case open
    case correct
    case wrong
    case powerUp
    case finalBuzzer = "final"
    case finalTie

    /// How late an effect may start before it is dropped: a sound that comes
    /// late no longer matches the moment it was for. The launch sound gets
    /// longer, since it may be requested before the clips are decoded.
    fileprivate var startDeadline: Double {
      self == .intro ? 1.5 : 0.4
    }
  }

  /// The audio files behind the effects, as Flutter asset paths.
  enum Clip: CaseIterable {
    case intro, swish, open, correct, swishFallback, wrong, powerUp, finalBuzzer, finalTie

    var asset: String {
      switch self {
      case .intro: "assets/sounds/intro.m4a"
      case .swish: "assets/sounds/swish.m4a"
      case .open: "assets/sounds/open.wav"
      case .correct: "assets/sounds/correct.wav"
      case .swishFallback: "assets/sounds/swish_fallback.wav"
      case .wrong: "assets/sounds/wrong.wav"
      case .powerUp: "assets/sounds/power_up.wav"
      case .finalBuzzer: "assets/sounds/final.wav"
      case .finalTie: "assets/sounds/final_tie.wav"
      }
    }
  }

  /// swish.m4a holds three different net swishes back to back:
  /// (offset, duration) in seconds.
  static let swishCuts: [(offset: Double, duration: Double)] = [
    (0, 0.5), (0.6, 0.4), (1.1, 0.65),
  ]
  private static let voiceCount = 6
  private static let log = Logger(subsystem: "com.hoopstrivia.app", category: "sound")

  /// Every effect is mixed in this format: 44.1 kHz stereo.
  static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)

  /// The serial queue all engine work runs on.
  let queue = DispatchQueue(label: "hoops-trivia.sound", qos: .userInitiated)
  private var engine = AVAudioEngine()
  private var voices: [Voice] = []
  /// The decoded clips, once loaded. Only touched on `queue`.
  private(set) var clips: [Clip: AVAudioPCMBuffer] = [:]
  /// The three cuts of swish.m4a. Only touched on `queue`.
  private(set) var swishes: [AVAudioPCMBuffer] = []
  private var playCount = 0
  private var observers: [NSObjectProtocol] = []

  /// - Parameter assetURL: resolves a Flutter asset path to its file in the
  ///   app bundle; called once per clip, before `init` returns.
  init(assetURL: (String) -> URL?) {
    let urls = Clip.allCases.reduce(into: [Clip: URL]()) { urls, clip in
      urls[clip] = assetURL(clip.asset)
    }
    queue.async { [self] in
      configureSession()
      load(urls)
      buildGraph()
    }
    observeSystemEvents()
  }

  deinit {
    for observer in observers {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  /// Plays `effect` now, or not at all if it cannot start in time.
  func play(_ effect: Effect) {
    let deadline = DispatchTime.now() + effect.startDeadline
    queue.async { [self] in
      let layers = layers(for: effect)
      // Start the engine even for an effect that turns out late: it warms
      // the hardware for the next one.
      guard !layers.isEmpty, startEngine(), DispatchTime.now() <= deadline else { return }
      for layer in layers {
        playCount += 1
        nextVoice()?.play(layer.buffer, volume: layer.volume, order: playCount, queue: queue)
      }
    }
  }

  /// Cuts off everything playing and releases the audio hardware until the
  /// next effect.
  func stopAll() {
    queue.async { [self] in stopEngine() }
  }

  // MARK: Playback

  /// What `effect` plays: one or more buffers, each at its own volume.
  /// Only call on `queue`.
  func layers(for effect: Effect) -> [(buffer: AVAudioPCMBuffer, volume: Float)] {
    typealias Layer = (buffer: AVAudioPCMBuffer?, volume: Float)
    let layers: [Layer]
    switch effect {
    case .intro: layers = [(clips[.intro], 0.8)]
    case .open: layers = [(clips[.open], 1)]
    case .correct:
      // A real net swish (one of three, at random) under the rising arpeggio;
      // the rendered noise swish stands in if the recording failed to load.
      let swish: Layer =
        if let cut = swishes.randomElement() { (cut, 0.9) } else { (clips[.swishFallback], 1) }
      layers = [swish, (clips[.correct], 1)]
    case .wrong: layers = [(clips[.wrong], 1)]
    case .powerUp: layers = [(clips[.powerUp], 1)]
    case .finalBuzzer: layers = [(clips[.finalBuzzer], 1)]
    case .finalTie: layers = [(clips[.finalTie], 1)]
    }
    return layers.compactMap { layer in layer.buffer.map { ($0, layer.volume) } }
  }

  /// A free voice, or else the one that started longest ago.
  private func nextVoice() -> Voice? {
    voices.first { !$0.isBusy } ?? voices.min { $0.order < $1.order }
  }

  private func startEngine() -> Bool {
    if engine.isRunning { return true }
    do {
      try AVAudioSession.sharedInstance().setActive(true)
      try engine.start()
      return true
    } catch {
      return false
    }
  }

  private func stopEngine() {
    voices.forEach { $0.stop() }
    engine.stop()
  }

  // MARK: Setup

  private func configureSession() {
    try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
  }

  /// A clip that fails to load is skipped: that effect stays silent.
  private func load(_ urls: [Clip: URL]) {
    guard let format = Self.format else { return }
    for clip in Clip.allCases {
      if let buffer = Self.decode(urls[clip], to: format) {
        clips[clip] = buffer
      } else {
        Self.log.warning("Could not load \(clip.asset, privacy: .public)")
      }
    }
    if let swish = clips.removeValue(forKey: .swish) {
      swishes = Self.swishCuts.compactMap { Self.slice(swish, offset: $0.offset, duration: $0.duration) }
    }
  }

  /// Players feed a submix that runs through Apple's peak limiter: like the
  /// web app's master compressor, it keeps layered sounds (a swish over the
  /// arpeggio) loud without clipping.
  private func buildGraph() {
    guard let format = Self.format else { return }
    let submix = AVAudioMixerNode()
    let limiter = AVAudioUnitEffect(
      audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect,
        componentSubType: kAudioUnitSubType_PeakLimiter,
        componentManufacturer: kAudioUnitManufacturer_Apple,
        componentFlags: 0,
        componentFlagsMask: 0))
    engine.attach(submix)
    engine.attach(limiter)
    voices = (0..<Self.voiceCount).map { _ in
      let voice = Voice()
      engine.attach(voice.node)
      engine.connect(
        voice.node, to: submix, fromBus: 0, toBus: submix.nextAvailableInputBus, format: format)
      return voice
    }
    engine.connect(submix, to: limiter, format: format)
    engine.connect(limiter, to: engine.mainMixerNode, format: format)
    // Between effects the players stop, so the engine can power the audio
    // hardware down when idle and bring it back on the next play.
    engine.isAutoShutdownEnabled = true
    engine.prepare()
  }

  private func configurationChanged(_ object: Any?) {
    queue.async { [self] in
      if object as? AVAudioEngine === engine { stopEngine() }
    }
  }

  /// After media services reset every audio object is invalid: start over
  /// with a new engine without touching the old one. Decoded clips are plain
  /// memory and survive.
  private func mediaServicesWereReset() {
    queue.async { [self] in
      engine = AVAudioEngine()
      configureSession()
      buildGraph()
    }
  }

  private func observeSystemEvents() {
    let center = NotificationCenter.default
    observers = [
      // The system has stopped the engine (a call, Siri, another app's
      // session): settle into the stopped state; the next effect restarts.
      center.addObserver(
        forName: AVAudioSession.interruptionNotification, object: nil, queue: nil
      ) { [weak self] notification in
        guard
          let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          AVAudioSession.InterruptionType(rawValue: raw) == .began
        else { return }
        self?.stopAll()
      },
      // The output hardware changed (headphones, a new sample rate): the
      // engine has stopped itself; the output node converts rates, so the
      // graph stands and the next effect restarts it.
      center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) {
        [weak self] notification in
        self?.configurationChanged(notification.object)
      },
      center.addObserver(
        forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil
      ) { [weak self] _ in
        self?.mediaServicesWereReset()
      },
      // Ambient sound does not play in the background; let the hardware go.
      center.addObserver(
        forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil
      ) { [weak self] _ in
        self?.stopAll()
      },
    ]
  }

  // MARK: Decoding

  /// Reads a whole audio file and converts it to `format`.
  static func decode(_ url: URL?, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
    guard let url,
      let file = try? AVAudioFile(forReading: url),
      let frames = AVAudioFrameCount(exactly: file.length),
      let source = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames),
      (try? file.read(into: source)) != nil
    else { return nil }
    return convert(source, to: format)
  }

  static func convert(_ source: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
    if source.format == format { return source }
    guard let converter = AVAudioConverter(from: source.format, to: format) else { return nil }
    if source.format.channelCount == 1 {
      // The rendered effects are mono: put them in both ears.
      converter.channelMap = Array(repeating: NSNumber(value: 0), count: Int(format.channelCount))
    }
    let ratio = format.sampleRate / source.format.sampleRate
    guard
      let capacity = AVAudioFrameCount(exactly: (Double(source.frameLength) * ratio).rounded(.up)),
      let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity + 1)
    else { return nil }
    var delivered = false
    var error: NSError?
    let status = converter.convert(to: output, error: &error) { _, inputStatus in
      if delivered {
        inputStatus.pointee = .endOfStream
        return nil
      }
      delivered = true
      inputStatus.pointee = .haveData
      return source
    }
    return status == .error || error != nil ? nil : output
  }

  /// Copies `duration` seconds from `offset` out of `buffer`.
  static func slice(_ buffer: AVAudioPCMBuffer, offset: Double, duration: Double) -> AVAudioPCMBuffer? {
    let rate = buffer.format.sampleRate
    guard
      let start = AVAudioFrameCount(exactly: (offset * rate).rounded()),
      let wanted = AVAudioFrameCount(exactly: (duration * rate).rounded()),
      start < buffer.frameLength
    else { return nil }
    let length = min(wanted, buffer.frameLength - start)
    guard let cut = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: length),
      let from = buffer.floatChannelData, let to = cut.floatChannelData
    else { return nil }
    for channel in 0..<Int(buffer.format.channelCount) {
      to[channel].update(from: from[channel] + Int(start), count: Int(length))
    }
    cut.frameLength = length
    return cut
  }
}

/// One player in the pool. Only touched on the sound engine's queue.
private final class Voice {
  let node = AVAudioPlayerNode()
  private(set) var isBusy = false
  /// When this voice last started, as a running count of effects played.
  private(set) var order = 0
  /// Bumped on every start and stop, so a completion from an earlier
  /// buffer cannot free the voice from under a later one.
  private var generation = 0

  func play(_ buffer: AVAudioPCMBuffer, volume: Float, order: Int, queue: DispatchQueue) {
    // AVAudioPlayerNode raises an exception if played while its engine is
    // down, which a hardware change can cause at any moment.
    guard node.engine?.isRunning == true else { return }
    stop()
    let ticket = generation
    isBusy = true
    self.order = order
    node.volume = volume
    node.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack) {
      [weak self] _ in
      // Never stop a player from inside its own completion callback.
      queue.async { self?.finish(ticket) }
    }
    node.play()
  }

  func stop() {
    generation += 1
    isBusy = false
    node.stop()
  }

  private func finish(_ ticket: Int) {
    guard ticket == generation else { return }
    stop()
  }
}
