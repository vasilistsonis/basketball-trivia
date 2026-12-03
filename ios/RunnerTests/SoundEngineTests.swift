import AVFoundation
import Flutter
import XCTest

@testable import Runner

/// The sound engine's clips: each one bundled and decoded into the single
/// mixing format, and each effect made of the clips it should be.
final class SoundEngineTests: XCTestCase {
  private let rate = 44_100.0

  // MARK: Bundled clips

  func testTheMixingFormatIsStereoAt44100Hz() throws {
    let format = try XCTUnwrap(SoundEngine.format)
    XCTAssertEqual(format.channelCount, 2)
    XCTAssertEqual(format.sampleRate, rate)
    XCTAssertEqual(format.commonFormat, .pcmFormatFloat32)
  }

  func testEveryClipIsBundledAndDecodesWholeIntoTheMixingFormat() throws {
    let format = try XCTUnwrap(SoundEngine.format)
    for clip in SoundEngine.Clip.allCases {
      let url = try XCTUnwrap(Self.bundled(clip.asset), "\(clip.asset) is not in the app bundle")
      let buffer = try XCTUnwrap(SoundEngine.decode(url, to: format), "\(clip.asset) does not decode")
      XCTAssertEqual(buffer.format, format, clip.asset)
      let file = try AVAudioFile(forReading: url)
      let seconds = Double(file.length) / file.processingFormat.sampleRate
      XCTAssertGreaterThan(seconds, 0, clip.asset)
      XCTAssertEqual(Double(buffer.frameLength) / rate, seconds, accuracy: 0.005, clip.asset)
    }
  }

  func testARenderedMonoEffectPlaysInBothEars() throws {
    // open.wav: 0.25 s of 16-bit mono at 44.1 kHz, from tool/render_sfx.dart.
    let format = try XCTUnwrap(SoundEngine.format)
    let url = try XCTUnwrap(Self.bundled(SoundEngine.Clip.open.asset))
    let buffer = try XCTUnwrap(SoundEngine.decode(url, to: format))

    XCTAssertEqual(buffer.frameLength, 11_025)
    XCTAssertEqual(Self.samples(buffer, channel: 0), Self.samples(buffer, channel: 1))
    XCTAssertGreaterThan(Self.samples(buffer, channel: 0).map(abs).max() ?? 0, 0.1)
  }

  func testAMissingFileDecodesToNothing() throws {
    let format = try XCTUnwrap(SoundEngine.format)
    XCTAssertNil(SoundEngine.decode(nil, to: format))
    XCTAssertNil(SoundEngine.decode(URL(fileURLWithPath: "/nonexistent/swish.m4a"), to: format))
  }

  // MARK: Conversion

  func testConvertingMonoAtAnotherRateDoublesTheChannelAndResamples() throws {
    let format = try XCTUnwrap(SoundEngine.format)
    let source = try Self.buffer(rate: 22_050, channels: 1, frames: 2_205) { _, frame in
      Float(sin(Double(frame) * 2 * .pi * 440 / 22_050) * 0.5)
    }

    let converted = try XCTUnwrap(SoundEngine.convert(source, to: format))

    XCTAssertEqual(converted.format, format)
    XCTAssertEqual(Double(converted.frameLength), 4_410, accuracy: 2)
    XCTAssertEqual(Self.samples(converted, channel: 0), Self.samples(converted, channel: 1))
    XCTAssertEqual(Self.samples(converted, channel: 0).map(abs).max() ?? 0, 0.5, accuracy: 0.05)
  }

  func testConvertingStereoAt48kHzResamples() throws {
    let format = try XCTUnwrap(SoundEngine.format)
    let source = try Self.buffer(rate: 48_000, channels: 2, frames: 4_800) { channel, _ in
      channel == 0 ? 0.25 : -0.25
    }

    let converted = try XCTUnwrap(SoundEngine.convert(source, to: format))

    XCTAssertEqual(converted.format, format)
    XCTAssertEqual(Double(converted.frameLength), 4_410, accuracy: 2)
    // Each channel keeps its own signal.
    let middle = Int(converted.frameLength) / 2
    XCTAssertEqual(Self.samples(converted, channel: 0)[middle], 0.25, accuracy: 0.01)
    XCTAssertEqual(Self.samples(converted, channel: 1)[middle], -0.25, accuracy: 0.01)
  }

  func testABufferAlreadyInTheMixingFormatIsUsedAsItIs() throws {
    let format = try XCTUnwrap(SoundEngine.format)
    let source = try Self.buffer(rate: rate, channels: 2, frames: 100) { _, _ in 0 }

    XCTAssertIdentical(SoundEngine.convert(source, to: format), source)
  }

  // MARK: Slicing

  func testASliceCopiesTheFramesItCovers() throws {
    let ramp = try Self.buffer(rate: rate, channels: 2, frames: 44_100) { channel, frame in
      Float(frame) + (channel == 0 ? 0 : 0.5)
    }

    let cut = try XCTUnwrap(SoundEngine.slice(ramp, offset: 0.5, duration: 0.25))

    XCTAssertEqual(cut.format, ramp.format)
    XCTAssertEqual(cut.frameLength, 11_025)
    XCTAssertEqual(Self.samples(cut, channel: 0).first, 22_050)
    XCTAssertEqual(Self.samples(cut, channel: 0).last, 33_074)
    XCTAssertEqual(Self.samples(cut, channel: 1).first, 22_050.5)
  }

  func testASliceStopsAtTheEndOfTheBuffer() throws {
    let buffer = try Self.buffer(rate: rate, channels: 2, frames: 44_100) { _, frame in Float(frame) }

    let tail = try XCTUnwrap(SoundEngine.slice(buffer, offset: 0.9, duration: 0.5))
    XCTAssertEqual(tail.frameLength, 4_410)
    XCTAssertEqual(Self.samples(tail, channel: 0).last, 44_099)

    XCTAssertNil(SoundEngine.slice(buffer, offset: 1, duration: 0.1))
    XCTAssertNil(SoundEngine.slice(buffer, offset: 2, duration: 0.1))
  }

  func testTheSwishRecordingHoldsAllThreeCuts() throws {
    let format = try XCTUnwrap(SoundEngine.format)
    let url = try XCTUnwrap(Self.bundled(SoundEngine.Clip.swish.asset))
    let swish = try XCTUnwrap(SoundEngine.decode(url, to: format))

    for cut in SoundEngine.swishCuts {
      XCTAssertLessThanOrEqual(cut.offset + cut.duration, Double(swish.frameLength) / rate + 0.001)
      let slice = try XCTUnwrap(SoundEngine.slice(swish, offset: cut.offset, duration: cut.duration))
      XCTAssertEqual(Double(slice.frameLength), (cut.duration * rate).rounded(), accuracy: 1)
    }
  }

  // MARK: The engine

  func testTheEngineLoadsEveryClipAndEveryEffectHasSound() {
    let engine = SoundEngine(assetURL: Self.bundled)

    let loaded = engine.queue.sync {
      (
        clips: Set(engine.clips.keys),
        swishes: engine.swishes.map(\.frameLength),
        layers: Dictionary(
          uniqueKeysWithValues: SoundEngine.Effect.allCases.map {
            ($0, engine.layers(for: $0).map(\.volume))
          })
      )
    }

    // swish.m4a is replaced by its three cuts.
    XCTAssertEqual(loaded.clips, Set(SoundEngine.Clip.allCases).subtracting([.swish]))
    XCTAssertEqual(loaded.swishes, [22_050, 17_640, 28_665])
    for effect in SoundEngine.Effect.allCases {
      XCTAssertFalse(loaded.layers[effect]?.isEmpty ?? true, "\(effect) is silent")
    }
    XCTAssertEqual(loaded.layers[.correct], [0.9, 1], "A recorded swish under the arpeggio")
    XCTAssertEqual(loaded.layers[.intro], [0.8])
  }

  func testWithoutTheSwishRecordingTheRenderedSwishStandsIn() {
    let engine = SoundEngine { $0.hasSuffix("/swish.m4a") ? nil : Self.bundled($0) }

    let correct = engine.queue.sync {
      (swishes: engine.swishes.count, layers: engine.layers(for: .correct))
    }

    XCTAssertEqual(correct.swishes, 0)
    XCTAssertEqual(correct.layers.map(\.volume), [1, 1])
    let fallback = engine.queue.sync { engine.clips[.swishFallback] }
    XCTAssertIdentical(correct.layers.first?.buffer, fallback)
  }

  func testAClipThatFailsToLoadLeavesOnlyItsEffectSilent() {
    let engine = SoundEngine { $0.hasSuffix("/wrong.wav") ? nil : Self.bundled($0) }

    let layers = engine.queue.sync {
      Dictionary(
        uniqueKeysWithValues: SoundEngine.Effect.allCases.map { ($0, engine.layers(for: $0).count) })
    }

    XCTAssertEqual(layers[.wrong], 0)
    for effect in SoundEngine.Effect.allCases where effect != .wrong {
      XCTAssertGreaterThan(layers[effect] ?? 0, 0, "\(effect)")
    }
  }

  /// More layers than voices: the oldest voices are reused, and nothing
  /// raises (AVAudioPlayerNode throws Objective-C exceptions on misuse).
  func testPlayingMoreThanTheVoicePoolHoldsThenStopping() {
    let engine = SoundEngine(assetURL: Self.bundled)
    for _ in 0..<4 {
      for effect in SoundEngine.Effect.allCases { engine.play(effect) }
    }
    engine.queue.sync {}
    engine.stopAll()
    engine.play(.open)
    engine.queue.sync {}
  }

  // MARK: Helpers

  /// Resolves a Flutter asset path to its file in the host app's bundle, as
  /// the plugin's registrar does.
  private static func bundled(_ asset: String) -> URL? {
    Bundle.main.url(forResource: FlutterDartProject.lookupKey(forAsset: asset), withExtension: nil)
  }

  private static func buffer(
    rate: Double, channels: AVAudioChannelCount, frames: AVAudioFrameCount,
    sample: (Int, Int) -> Float
  ) throws -> AVAudioPCMBuffer {
    let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels))
    let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
    buffer.frameLength = frames
    let data = try XCTUnwrap(buffer.floatChannelData)
    for channel in 0..<Int(channels) {
      for frame in 0..<Int(frames) {
        data[channel][frame] = sample(channel, frame)
      }
    }
    return buffer
  }

  private static func samples(_ buffer: AVAudioPCMBuffer, channel: Int) -> [Float] {
    guard let data = buffer.floatChannelData else { return [] }
    return Array(UnsafeBufferPointer(start: data[channel], count: Int(buffer.frameLength)))
  }
}
