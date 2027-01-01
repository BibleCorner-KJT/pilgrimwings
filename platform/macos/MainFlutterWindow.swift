// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import Cocoa
import FlutterMacOS
import UserNotifications

/// The window of the app, and the few things it asks of the Mac itself.
class MainFlutterWindow: NSWindow, UNUserNotificationCenterDelegate {
  private var sounds: Sounds?

  override func awakeFromNib() {
    let c = FlutterViewController()
    contentViewController = c
    title = "KJT PilgrimWings"
    minSize = NSSize(width: 380, height: 560)
    let room = (screen ?? NSScreen.main)?.visibleFrame.size ?? NSSize(width: 1280, height: 860)
    setContentSize(NSSize(width: min(1240, room.width * 0.9), height: min(840, room.height * 0.9)))
    center()
    setFrameAutosaveName("PilgrimWings")
    RegisterGeneratedPlugins(registry: c)
    let m = c.engine.binaryMessenger
    sounds = Sounds(m)
    UNUserNotificationCenter.current().delegate = self
    FlutterMethodChannel(name: "safe_travels/native", binaryMessenger: m).setMethodCallHandler { call, result in
      let a = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "sizeOf": result(Words.size((a["png"] as? FlutterStandardTypedData)?.data ?? Data()))
      case "pixels":
        let d = (a["png"] as? FlutterStandardTypedData)?.data ?? Data(), most = a["most"] as? Int ?? 0
        DispatchQueue.global(qos: .userInitiated).async {
          let p = Words.pixels(d, most)
          DispatchQueue.main.async { result(p.map { [FlutterStandardTypedData(bytes: $0.0), $0.1, $0.2] as [Any] }) }
        }
      case "words":
        let d = (a["png"] as? FlutterStandardTypedData)?.data ?? Data()
        DispatchQueue.global(qos: .userInitiated).async {
          let t = Words.read(d)
          DispatchQueue.main.async { result(t) }
        }
      case "askNotify":
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        result(nil)
      case "notify":
        let n = UNMutableNotificationContent()
        n.title = a["title"] as? String ?? ""
        n.body = a["body"] as? String ?? ""
        n.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: n, trigger: nil))
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
    super.awakeFromNib()
  }

  func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
    done([.banner, .list, .sound])
  }
}
