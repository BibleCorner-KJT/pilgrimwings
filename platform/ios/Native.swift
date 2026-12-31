// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import Flutter
import PhotosUI
import UIKit
import Vision

/// What the app asks of the iPhone itself. The Android part answers the same questions.
class Native: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIDocumentPickerDelegate, PHPickerViewControllerDelegate {
  static let shared = Native()
  private var place: Place!, sky: Sky!, sounds: Sounds!
  private var files: [Data] = []
  private var photo: FlutterResult?, photos: FlutterResult?, saving: FlutterResult?
  private var saved: URL?
  private(set) var hidden = false

  func start(_ r: FlutterPluginRegistrar) {
    place = Place()
    sky = Sky(r.textures())
    sounds = Sounds(r.messenger())
    FlutterEventChannel(name: "safe_travels/sky", binaryMessenger: r.messenger()).setStreamHandler(sky)
    FlutterMethodChannel(name: "safe_travels/native", binaryMessenger: r.messenger()).setMethodCallHandler { [weak self] c, result in
      do { try self?.handle(c, result) } catch { result(FlutterError(code: "failed", message: "\(type(of: error))", details: nil)) }
    }
  }

  /// A ticket from the files, a mail or another app. It is read once and the copy is removed.
  func take(_ c: Set<UIOpenURLContext>) {
    for x in c where x.url.isFileURL {
      let open = x.url.startAccessingSecurityScopedResource()
      if let n = (try? x.url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, n < 40_000_000, files.count < 20, let d = try? Data(contentsOf: x.url) { files.append(d) }
      if open { x.url.stopAccessingSecurityScopedResource() }
      if x.url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: x.url) }
    }
  }

  /// The app is no longer on the screen: nothing listens, nothing looks.
  func away() {
    place?.stop()
    sky?.close()
    sounds?.stop()
    UIApplication.shared.isIdleTimerDisabled = false
  }

  private var top: UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var v = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController ?? scenes.first?.windows.first?.rootViewController
    while let n = v?.presentedViewController, !n.isBeingDismissed { v = n }
    return v
  }

  private func share(_ things: [Any]) {
    guard let v = top else { return }
    let s = UIActivityViewController(activityItems: things, applicationActivities: nil)
    s.popoverPresentationController?.sourceView = v.view
    s.popoverPresentationController?.sourceRect = CGRect(x: v.view.bounds.midX, y: v.view.bounds.midY, width: 1, height: 1)
    v.present(s, animated: true)
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) throws {
    let a = call.arguments as? [String: Any] ?? [:]
    func bytes(_ v: Any?) -> Data { (v as? FlutterStandardTypedData)?.data ?? Data() }
    switch call.method {
    // The app then removes its own files, because an iPhone lets no app empty and close itself.
    case "wipe":
      Way.shared.end()
      Locked.drop("way")
      Bell.shared.forget()
      Locked.forget()
      result(false)
    case "wrap": result(FlutterStandardTypedData(bytes: try Locked.lock(bytes(call.arguments))))
    case "unwrap": result(FlutterStandardTypedData(bytes: try Locked.open(bytes(call.arguments))))
    case "fingerThere": result(Locked.fingerThere())
    case "fingerLock":
      try Locked.fingerLock(bytes(a["data"]))
      result(FlutterStandardTypedData(bytes: Data([1])))
    case "fingerOpen":
      Locked.fingerOpen(a["title"] as? String ?? "", a["no"] as? String ?? "") { d, why in
        result(d.map { FlutterStandardTypedData(bytes: $0) } ?? FlutterError(code: why, message: nil, details: nil))
      }
    case "hideRecent":
      hidden = call.arguments as? Bool ?? false
      result(nil)
    case "photo":
      guard UIImagePickerController.isSourceTypeAvailable(.camera), let v = top else {
        return result(FlutterError(code: "none", message: nil, details: nil))
      }
      photo?(nil)
      photo = result
      let p = UIImagePickerController()
      p.sourceType = .camera
      p.delegate = self
      v.present(p, animated: true)
    // The phone's own picker: the app sees only the pictures that are chosen.
    case "photos":
      guard let v = top else { return result([]) }
      photos?([])
      photos = result
      var c = PHPickerConfiguration()
      c.filter = .images
      c.selectionLimit = 10
      let p = PHPickerViewController(configuration: c)
      p.delegate = self
      v.present(p, animated: true)
    case "words":
      let d = bytes(a["png"])
      DispatchQueue.global(qos: .userInitiated).async {
        let t = Native.words(d)
        DispatchQueue.main.async { result(t) }
      }
    case "language":
      Bell.shared.words(call.arguments as? String ?? "{}")
      result(nil)
    case "shared":
      result(files.map { FlutterStandardTypedData(bytes: $0) })
      files = []
    case "sharePicture":
      let f = FileManager.default.temporaryDirectory.appendingPathComponent("PilgrimWings.png")
      try bytes(call.arguments).write(to: f)
      share([f])
      result(nil)
    case "share":
      share([call.arguments as? String ?? ""])
      result(nil)
    case "save":
      guard let v = top else { return result(false) }
      saving?(false)
      let f = FileManager.default.temporaryDirectory.appendingPathComponent(a["name"] as? String ?? "PilgrimWings.backup")
      try (a["text"] as? String ?? "").write(to: f, atomically: true, encoding: .utf8)
      saving = result
      saved = f
      let p = UIDocumentPickerViewController(forExporting: [f], asCopy: true)
      p.delegate = self
      v.present(p, animated: true)
    case "askNotify":
      Bell.shared.ask()
      result(nil)
    case "notify":
      Bell.shared.say(a["title"] as? String ?? "", a["body"] as? String ?? "")
      result(nil)
    case "plan": Bell.shared.plan(a["items"] as? String ?? "[]") { result(nil) }
    // Only for the test on the virtual phone.
    case "planned": Bell.shared.pending { result($0) }
    case "locate": place.locate(result)
    case "lastPlace": result(place.last())
    case "locateStop":
      place.stop()
      result(nil)
    case "skyOpen": sky.open(result)
    case "skyClose":
      sky.close()
      result(nil)
    case "skyNorth": place.north(result)
    // An iPhone does not tell how many satellites it hears.
    case "heard": result([0, 0])
    case "awake":
      UIApplication.shared.isIdleTimerDisabled = a["on"] as? Bool ?? false
      result(nil)
    case "way":
      let key = a["key"] as? String ?? ""
      if key.isEmpty {
        Way.shared.end()
        result(false)
      } else {
        result(Way.shared.start(key, a["name"] as? String ?? "", Date(timeIntervalSince1970: ((a["until"] as? NSNumber)?.doubleValue ?? 0) / 1000)))
      }
    case "wayOn": result(Way.shared.running)
    case "wayTake": result(Way.shared.take())
    default: result(FlutterMethodNotImplemented)
    }
  }

  func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo i: [UIImagePickerController.InfoKey: Any]) {
    let d = (i[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.92)
    p.dismiss(animated: true)
    photo?(d.map { FlutterStandardTypedData(bytes: $0) })
    photo = nil
  }

  func imagePickerControllerDidCancel(_ p: UIImagePickerController) {
    p.dismiss(animated: true)
    photo?(nil)
    photo = nil
  }

  func picker(_ p: PHPickerViewController, didFinishPicking all: [PHPickerResult]) {
    p.dismiss(animated: true)
    guard let r = photos else { return }
    photos = nil
    var got = [Data?](repeating: nil, count: all.count)
    let g = DispatchGroup()
    for (n, x) in all.enumerated() where x.itemProvider.canLoadObject(ofClass: UIImage.self) {
      g.enter()
      x.itemProvider.loadObject(ofClass: UIImage.self) { o, _ in
        let d = (o as? UIImage)?.jpegData(compressionQuality: 0.92)
        DispatchQueue.main.async {
          got[n] = d
          g.leave()
        }
      }
    }
    g.notify(queue: .main) { r(got.compactMap { $0 }.map { FlutterStandardTypedData(bytes: $0) }) }
  }

  private func finish(_ ok: Bool) {
    if let f = saved { try? FileManager.default.removeItem(at: f) }
    saved = nil
    saving?(ok)
    saving = nil
  }

  func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(!urls.isEmpty) }
  func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { finish(false) }

  /// Printed words in a picture, read on the phone itself, row by row from the top.
  static func words(_ d: Data) -> String {
    guard let i = UIImage(data: d)?.cgImage else { return "" }
    let q = VNRecognizeTextRequest()
    q.recognitionLevel = .accurate
    // Codes and names are no words: nothing is corrected.
    q.usesLanguageCorrection = false
    q.recognitionLanguages = ["en-US"]
    try? VNImageRequestHandler(cgImage: i, options: [:]).perform([q])
    var rows: [[(CGRect, String)]] = []
    for o in (q.results ?? []).sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
      guard let t = o.topCandidates(1).first?.string else { continue }
      if let f = rows.last?.first?.0, abs(f.midY - o.boundingBox.midY) < min(f.height, o.boundingBox.height) * 0.5 {
        rows[rows.count - 1].append((o.boundingBox, t))
      } else {
        rows.append([(o.boundingBox, t)])
      }
    }
    return rows.map { $0.sorted { $0.0.minX < $1.0.minX }.map { $0.1 }.joined(separator: "  ") }.joined(separator: "\n") + "\n"
  }
}
