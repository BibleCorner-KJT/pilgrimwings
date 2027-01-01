// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import Flutter
import UIKit
import UserNotifications

/// The reminders. The phone itself keeps the moments and speaks up, also in flight mode and when the app is closed.
/// No server is asked and none knows of them.
class Bell: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Bell()
  private let center = UNUserNotificationCenter.current()
  private static let rings = 8, gap = 18.0
  private var last: String?

  static func word(_ s: String) -> String {
    (UserDefaults.standard.dictionary(forKey: "words") as? [String: String])?[s] ?? s
  }

  func words(_ json: String) {
    if let d = json.data(using: .utf8), let m = try? JSONSerialization.jsonObject(with: d) as? [String: String] {
      UserDefaults.standard.set(m, forKey: "words")
    }
    kinds()
  }

  /// The buttons below a notification.
  private func kinds() {
    let stop = UNNotificationAction(identifier: "stop", title: Bell.word("Stop"), options: [])
    let later = UNNotificationAction(identifier: "later", title: Bell.word("10 more minutes"), options: [])
    center.setNotificationCategories([
      UNNotificationCategory(identifier: "wake", actions: [later, stop], intentIdentifiers: [], options: [.customDismissAction]),
      UNNotificationCategory(identifier: "way", actions: [stop], intentIdentifiers: [], options: []),
    ])
  }

  /// Until the person says yes, the phone throws every planned moment away, so they are planned once more after it.
  /// [quietly] asks nobody and is only for the test on the virtual phone.
  func ask(quietly: Bool = false, done: @escaping () -> Void = {}) {
    center.requestAuthorization(options: quietly ? [.alert, .sound, .provisional] : [.alert, .sound]) { yes, _ in
      DispatchQueue.main.async {
        if yes, let l = self.last { self.plan(l, done: done) } else { done() }
      }
    }
  }

  func say(_ title: String, _ body: String, id: String? = nil, kind: String = "", loud: Bool = true) {
    let c = UNMutableNotificationContent()
    c.title = title
    c.body = body
    c.categoryIdentifier = kind
    if loud { c.sound = .default }
    center.add(UNNotificationRequest(identifier: id ?? "say-\(title.hashValue)-\(body.hashValue)", content: c, trigger: nil))
  }

  func take(_ id: String) {
    center.removeDeliveredNotifications(withIdentifiers: [id])
    center.removePendingNotificationRequests(withIdentifiers: [id])
  }

  private func at(_ ms: Double) -> UNNotificationTrigger? {
    let s = ms / 1000 - Date().timeIntervalSince1970
    return s < 1 ? nil : UNTimeIntervalNotificationTrigger(timeInterval: s, repeats: false)
  }

  /// All moments at once; those from before are forgotten. A phone keeps 64 at most, so the nearest come first.
  func plan(_ json: String, done: @escaping () -> Void) {
    last = json
    let all = (json.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [[String: Any]]) ?? []
    func ms(_ j: [String: Any]) -> Double { (j["at"] as? NSNumber)?.doubleValue ?? 0 }
    center.getPendingNotificationRequests { old in
      self.center.removePendingNotificationRequests(withIdentifiers: old.map { $0.identifier }.filter { $0.hasPrefix("plan-") || $0.hasPrefix("wake-") })
      for (n, j) in all.filter({ $0["wake"] == nil && $0["card"] == nil }).sorted(by: { ms($0) < ms($1) }).prefix(40).enumerated() {
        guard let t = self.at(ms(j)) else { continue }
        let c = UNMutableNotificationContent()
        c.sound = .default
        if j["item"] != nil {
          // An iPhone lets no app look for a plane while it is closed, so it says when to open it.
          c.title = Bell.word("Your flight is today")
          c.body = Bell.word("Open PilgrimWings to follow it.")
        } else {
          c.title = j["title"] as? String ?? ""
          c.body = j["body"] as? String ?? ""
        }
        self.center.add(UNNotificationRequest(identifier: "plan-\(n)", content: c, trigger: t))
      }
      if let j = all.first(where: { $0["wake"] != nil }), let w = j["wake"] as? [String: Any] {
        self.wake(ms(j), w["title"] as? String ?? "", w["body"] as? String ?? "", w["sound"] as? Bool ?? false, "wake")
      }
      DispatchQueue.main.async(execute: done)
    }
  }

  /// An iPhone ends a notification by itself, so it comes again and again until somebody taps.
  private func wake(_ ms: Double, _ title: String, _ body: String, _ loud: Bool, _ name: String) {
    let file = Bell.tone(loud)
    for n in 0..<Bell.rings {
      guard let t = at(ms + Double(n) * Bell.gap * 1000) else { continue }
      let c = UNMutableNotificationContent()
      c.title = title
      c.body = body
      c.categoryIdentifier = "wake"
      c.threadIdentifier = "wake"
      c.userInfo = ["sound": loud]
      c.sound = file.map { UNNotificationSound(named: UNNotificationSoundName($0)) } ?? .default
      center.add(UNNotificationRequest(identifier: "\(name)-\(n)", content: c, trigger: t))
    }
  }

  private func hush() {
    let all = (0..<Bell.rings).flatMap { ["wake-\($0)", "again-\($0)"] }
    center.removePendingNotificationRequests(withIdentifiers: all)
    center.removeDeliveredNotifications(withIdentifiers: all)
  }

  /// The alarm of the games for fifteen seconds, or silence, which only makes the phone tremble.
  private static func tone(_ loud: Bool) -> String? {
    let name = loud ? "wake-loud.wav" : "wake-still.wav"
    guard let lib = try? FileManager.default.url(for: .libraryDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else { return nil }
    let dir = lib.appendingPathComponent("Sounds"), f = dir.appendingPathComponent(name)
    if FileManager.default.fileExists(atPath: f.path) { return name }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var rate = 22050
    var pcm = [Int16](repeating: 0, count: rate * 2)
    if loud {
      let key = FlutterDartProject.lookupKey(forAsset: "assets/sound/alarm.wav")
      guard let p = Bundle.main.path(forResource: key, ofType: nil), let d = FileManager.default.contents(atPath: p), let w = Wav(d) else { return nil }
      rate = w.rate
      pcm = []
      while pcm.count < rate * 15 { pcm += w.pcm }
    }
    return (try? Wav.file(pcm, rate).write(to: f)) == nil ? nil : name
  }

  func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification, withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
    done(n.request.identifier == Way.note ? [.list] : [.banner, .list, .sound])
  }

  func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
    let q = r.notification.request
    switch q.content.categoryIdentifier {
    case "wake":
      hush()
      if r.actionIdentifier == "later" {
        wake((Date().timeIntervalSince1970 + 600) * 1000, q.content.title, q.content.body, q.content.userInfo["sound"] as? Bool ?? false, "again")
      }
    case "way":
      if r.actionIdentifier == "stop" { DispatchQueue.main.async { Way.shared.end() } }
    default: break
    }
    done()
  }

  func forget() {
    last = nil
    center.removeAllPendingNotificationRequests()
    center.removeAllDeliveredNotifications()
    UserDefaults.standard.removeObject(forKey: "words")
  }

  func pending(_ then: @escaping ([String]) -> Void) {
    center.getPendingNotificationRequests { l in DispatchQueue.main.async { then(l.map { $0.identifier }.sorted()) } }
  }
}
