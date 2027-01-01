// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import AVFoundation
#if os(macOS)
import FlutterMacOS
#else
import Flutter
#endif

/// A plain sound file: sixteen bits, one or two channels, made into one.
struct Wav {
  let rate: Int
  let pcm: [Int16]

  init?(_ d: Data) {
    let b = [UInt8](d)
    func n(_ at: Int, _ size: Int) -> Int { (0..<size).reduce(0) { $0 | Int(b[at + $1]) << (8 * $1) } }
    guard b.count > 44, b[0] == 0x52, b[8] == 0x57 else { return nil }
    var at = 12, channels = 1, hz = 0, out: [Int16]?
    while at + 8 <= b.count {
      let size = n(at + 4, 4), from = at + 8
      if b[at] == 0x66, b[at + 1] == 0x6d, from + 16 <= b.count {
        guard n(from, 2) == 1, n(from + 14, 2) == 16 else { return nil }
        channels = max(1, n(from + 2, 2))
        hz = n(from + 4, 4)
      } else if b[at] == 0x64, b[at + 1] == 0x61 {
        let end = min(b.count, from + size), step = 2 * channels
        out = stride(from: from, to: end - step + 1, by: step).map { Int16(truncatingIfNeeded: n($0, 2)) }
        break
      }
      at = from + size + size % 2
    }
    guard hz > 0, let p = out, !p.isEmpty else { return nil }
    (rate, pcm) = (hz, p)
  }

  static func file(_ pcm: [Int16], _ rate: Int) -> Data {
    var d = Data()
    func text(_ s: String) { d.append(s.data(using: .ascii)!) }
    func n(_ v: Int, _ size: Int) { for k in 0..<size { d.append(UInt8(v >> (8 * k) & 255)) } }
    text("RIFF"); n(36 + pcm.count * 2, 4); text("WAVEfmt "); n(16, 4); n(1, 2); n(1, 2); n(rate, 4); n(rate * 2, 4); n(2, 2); n(16, 2)
    text("data"); n(pcm.count * 2, 4)
    pcm.withUnsafeBytes { d.append(contentsOf: $0) }
    return d
  }
}

/// The sounds of the games. Music of another app, calls and the silent switch always come first.
class Sounds {
  private class Voice {
    let node = AVAudioPlayerNode(), pitch = AVAudioUnitVarispeed()
    var loop = ""
  }

  private let engine = AVAudioEngine()
  private let form = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
  private var voices: [Voice] = [], next = 0
  private var sounds: [String: AVAudioPCMBuffer] = [:]
  private var mine = false

  init(_ m: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "safe_travels/sound", binaryMessenger: m).setMethodCallHandler { [weak self] call, result in
      guard let me = self else { return result(nil) }
      let a = call.arguments as? [String: Any] ?? [:], name = a["name"] as? String ?? ""
      let volume = Float(a["volume"] as? Double ?? 1)
      switch call.method {
      case "load":
        me.load(name, (a["wav"] as? FlutterStandardTypedData)?.data ?? Data())
        result(nil)
      case "begin": result(me.begin())
      case "play":
        me.play(name, volume, Float(a["pitch"] as? Double ?? 1))
        result(nil)
      case "loop":
        me.loop(name, volume)
        result(nil)
      case "stop":
        me.stop()
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
#if os(iOS)
    // A call or an alarm: quiet at once.
    NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in self?.stop() }
#endif
  }

  private func load(_ name: String, _ d: Data) {
    guard let w = Wav(d) else { return }
    let k = Double(w.rate) / 44100, n = Int(Double(w.pcm.count) / k)
    guard n > 0, let b = AVAudioPCMBuffer(pcmFormat: form, frameCapacity: AVAudioFrameCount(n)) else { return }
    b.frameLength = AVAudioFrameCount(n)
    let out = b.floatChannelData![0]
    for i in 0..<n {
      let x = Double(i) * k, j = Int(x), f = Float(x - Double(j))
      let p = Float(w.pcm[min(j, w.pcm.count - 1)]), q = Float(w.pcm[min(j + 1, w.pcm.count - 1)])
      out[i] = (p + (q - p) * f) / 32768
    }
    sounds[name] = b
  }

  private func begin() -> Bool {
    if mine, engine.isRunning { return true }
#if os(iOS)
    let s = AVAudioSession.sharedInstance()
    if s.isOtherAudioPlaying { return false }
#endif
    if voices.isEmpty {
      for _ in 0..<12 {
        let v = Voice()
        engine.attach(v.node)
        engine.attach(v.pitch)
        engine.connect(v.node, to: v.pitch, format: form)
        engine.connect(v.pitch, to: engine.mainMixerNode, format: form)
        voices.append(v)
      }
    }
    do {
#if os(iOS)
      try s.setCategory(.ambient)
      try s.setActive(true)
#endif
      try engine.start()
      mine = true
    } catch {
      mine = false
    }
    return mine
  }

  private func play(_ name: String, _ volume: Float, _ pitch: Float) {
    guard mine, engine.isRunning, let b = sounds[name] else { return }
    // The oldest short sound gives its place; what goes on without an end keeps it.
    for _ in voices {
      next = (next + 1) % voices.count
      if voices[next].loop.isEmpty { break }
    }
    let v = voices[next]
    guard v.loop.isEmpty else { return }
    v.node.stop()
    v.pitch.rate = min(2, max(0.5, pitch))
    v.node.volume = volume
    v.node.scheduleBuffer(b, at: nil, options: [])
    v.node.play()
  }

  private func loop(_ name: String, _ volume: Float) {
    if let v = voices.first(where: { $0.loop == name }) {
      v.node.volume = volume
      if volume <= 0 {
        v.node.stop()
        v.loop = ""
      }
      return
    }
    guard mine, engine.isRunning, volume > 0, let b = sounds[name], voices.filter({ !$0.loop.isEmpty }).count < 6,
      let v = voices.first(where: { $0.loop.isEmpty }) else { return }
    v.node.stop()
    v.loop = name
    v.pitch.rate = 1
    v.node.volume = volume
    v.node.scheduleBuffer(b, at: nil, options: .loops)
    v.node.play()
  }

  func stop() {
    for v in voices {
      v.node.stop()
      v.loop = ""
    }
    guard mine else { return }
    mine = false
    engine.stop()
#if os(iOS)
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
#endif
  }
}
