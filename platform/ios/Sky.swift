// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import AVFoundation
import CoreMotion
import Flutter
import UIKit

/// The page "Sky view": how the phone is held, and what its camera sees. The picture goes to the screen and nowhere
/// else: no photo and no film is made.
class Sky: NSObject, FlutterStreamHandler, FlutterTexture, AVCaptureVideoDataOutputSampleBufferDelegate {
  private let motion = CMMotionManager()
  private let textures: FlutterTextureRegistry
  private let work = DispatchQueue(label: "sky")
  private let guardian = NSLock()
  private var camera: AVCaptureSession?
  private var id: Int64 = 0
  private var picture: CVPixelBuffer?

  init(_ t: FlutterTextureRegistry) { textures = t }

  func onListen(withArguments a: Any?, eventSink out: @escaping FlutterEventSink) -> FlutterError? {
    guard motion.isDeviceMotionAvailable, CMMotionManager.availableAttitudeReferenceFrames().contains(.xMagneticNorthZVertical) else {
      out(FlutterEndOfEventStream)
      return nil
    }
    motion.showsDeviceMovementDisplay = true
    motion.deviceMotionUpdateInterval = 0.02
    motion.startDeviceMotionUpdates(using: .xMagneticNorthZVertical, to: .main) { d, _ in
      guard let d = d else { return }
      out(Sky.held(d.attitude.rotationMatrix, d.gravity, d.magneticField.accuracy))
    }
    return nil
  }

  /// From the phone's own frame to east, north and up, row by row, as the app wants it.
  static func held(_ m: CMRotationMatrix, _ g: CMAcceleration, _ sure: CMMagneticFieldCalibrationAccuracy) -> [Double] {
    // The frame of the phone's maker: x to the north, z up, so y to the west. Which way the matrix turns is
    // seen from the weight: it always points down.
    let a = [m.m11, m.m12, m.m13, m.m21, m.m22, m.m23, m.m31, m.m32, m.m33]
    let one = abs(g.x + m.m13) + abs(g.y + m.m23) + abs(g.z + m.m33), two = abs(g.x + m.m31) + abs(g.y + m.m32) + abs(g.z + m.m33)
    func col(_ n: Int) -> [Double] { one <= two ? [a[n], a[n + 3], a[n + 6]] : [a[n * 3], a[n * 3 + 1], a[n * 3 + 2]] }
    let s: Double = sure == .high ? 3 : sure == .medium ? 2 : sure == .low ? 1 : 0
    return col(1).map { -$0 } + col(0) + col(2) + [s, -1, -1]
  }

  func onCancel(withArguments a: Any?) -> FlutterError? {
    motion.stopDeviceMotionUpdates()
    return nil
  }

  func open(_ result: @escaping FlutterResult) {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: begin(result)
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { ok in
        DispatchQueue.main.async { ok ? self.begin(result) : result(FlutterError(code: "denied", message: nil, details: nil)) }
      }
    default: result(FlutterError(code: "denied", message: nil, details: nil))
    }
  }

  private func begin(_ result: @escaping FlutterResult) {
    close()
    guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
      return result(FlutterError(code: "none", message: nil, details: nil))
    }
    let s = AVCaptureSession(), o = AVCaptureVideoDataOutput()
    s.sessionPreset = s.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
    guard let i = try? AVCaptureDeviceInput(device: d), s.canAddInput(i), s.canAddOutput(o) else {
      return result(FlutterError(code: "failed", message: nil, details: nil))
    }
    s.addInput(i)
    o.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true]
    o.alwaysDiscardsLateVideoFrames = true
    o.setSampleBufferDelegate(self, queue: work)
    s.addOutput(o)
    if let c = o.connection(with: .video) {
      if c.isVideoOrientationSupported { c.videoOrientation = .portrait }
      // A picture that is cut and moved to look calm would no longer fit the sky.
      if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = .off }
    }
    let z = CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription)
    let wide = Double(max(z.width, z.height)), narrow = Double(min(z.width, z.height))
    let view = Double(d.activeFormat.videoFieldOfView) * .pi / 180
    camera = s
    id = textures.register(self)
    work.async { s.startRunning() }
    result(["id": id, "w": Int(narrow), "h": Int(wide), "focal": wide / 2 / tan(view / 2), "turn": 0, "upright": true] as [String: Any])
  }

  func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
    guard let p = CMSampleBufferGetImageBuffer(b) else { return }
    guardian.lock()
    picture = p
    guardian.unlock()
    DispatchQueue.main.async { if self.camera != nil { self.textures.textureFrameAvailable(self.id) } }
  }

  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
    guardian.lock()
    defer { guardian.unlock() }
    return picture.map { Unmanaged.passRetained($0) }
  }

  func close() {
    guard let s = camera else { return }
    camera = nil
    textures.unregisterTexture(id)
    work.async { s.stopRunning() }
    guardian.lock()
    picture = nil
    guardian.unlock()
  }
}
