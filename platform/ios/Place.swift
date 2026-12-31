// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import CoreLocation
import Flutter
import UIKit

/// Where the phone is, only after a tap and only while the page is open.
class Place: NSObject, CLLocationManagerDelegate {
  private let m = CLLocationManager()
  private var asking: FlutterResult?
  private var fix: CLLocation?
  private var searching = false

  /// How far the needle is from true north, where the phone can tell.
  private var needle: Double?

  override init() {
    super.init()
    m.delegate = self
    m.desiredAccuracy = kCLLocationAccuracyBest
  }

  static func numbers(_ l: CLLocation) -> [Double] {
    [l.coordinate.latitude, l.coordinate.longitude, l.verticalAccuracy > 0 ? l.altitude : .nan, l.speed >= 0 ? l.speed : .nan,
     l.course >= 0 ? l.course : .nan, max(0, -l.timestamp.timeIntervalSinceNow), l.horizontalAccuracy]
  }

  func locate(_ result: @escaping FlutterResult) {
    switch m.authorizationStatus {
    case .notDetermined:
      asking?(FlutterError(code: "denied", message: nil, details: nil))
      asking = result
      m.requestWhenInUseAuthorization()
    case .authorizedAlways, .authorizedWhenInUse:
      if !searching {
        searching = true
        m.startUpdatingLocation()
      }
      result((fix ?? Way.shared.last).map(Place.numbers))
    default:
      result(FlutterError(code: "denied", message: nil, details: nil))
    }
  }

  func locationManagerDidChangeAuthorization(_ c: CLLocationManager) {
    guard c.authorizationStatus != .notDetermined, let r = asking else { return }
    asking = nil
    locate(r)
  }

  func locationManager(_ c: CLLocationManager, didUpdateLocations l: [CLLocation]) {
    // What the phone remembered from before is no place of now.
    if let x = l.last, x.horizontalAccuracy >= 0, -x.timestamp.timeIntervalSinceNow < 60 { fix = x }
  }

  func locationManager(_ c: CLLocationManager, didFailWithError e: Error) {}

  func stop() {
    if searching { m.stopUpdatingLocation() }
    searching = false
    fix = nil
  }

  func last() -> [Double]? {
    guard [.authorizedAlways, .authorizedWhenInUse].contains(m.authorizationStatus) else { return nil }
    guard let l = m.location, -l.timestamp.timeIntervalSinceNow < 600, l.horizontalAccuracy >= 0, l.horizontalAccuracy < 2000 else { return [] }
    return [l.coordinate.latitude, l.coordinate.longitude, l.verticalAccuracy > 0 ? l.altitude : .nan]
  }

  func locationManager(_ c: CLLocationManager, didUpdateHeading h: CLHeading) {
    if h.trueHeading >= 0 { needle = (h.trueHeading - h.magneticHeading + 540).truncatingRemainder(dividingBy: 360) - 180 }
  }

  func north(_ result: @escaping FlutterResult) {
    if let n = needle { return result(n) }
    guard CLLocationManager.headingAvailable() else { return result(0.0) }
    m.startUpdatingHeading()
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
      self.m.stopUpdatingHeading()
      result(self.needle ?? 0.0)
    }
  }
}

/// The way of one's own flight while the screen is off. It starts only from the open app, after a tap on the location
/// sign; the phone shows its own blue sign the whole time, and it ends by itself after the landing.
/// The places are written locked, for the app alone, and never sent.
class Way: NSObject, CLLocationManagerDelegate {
  static let shared = Way(), note = "way"
  private let m = CLLocationManager()
  private var key = "", until = Date.distantPast, flew = false, slow = 0, took = Date.distantPast
  private(set) var running = false
  private(set) var last: CLLocation?

  func start(_ key: String, _ name: String, _ until: Date) -> Bool {
    guard [.authorizedAlways, .authorizedWhenInUse].contains(m.authorizationStatus) else { return false }
    self.key = key
    self.until = until
    (flew, slow, took, running) = (false, 0, .distantPast, true)
    m.delegate = self
    m.desiredAccuracy = kCLLocationAccuracyHundredMeters
    m.activityType = .airborne
    m.pausesLocationUpdatesAutomatically = false
    m.allowsBackgroundLocationUpdates = true
    m.showsBackgroundLocationIndicator = true
    m.startUpdatingLocation()
    Bell.shared.say(Bell.word("The way you fly") + (name.isEmpty ? "" : ": \(name)"),
      Bell.word("Your way is kept on this phone, also with the screen off. It ends after the landing."), id: Way.note, kind: "way", loud: false)
    return true
  }

  func end() {
    guard running else { return }
    running = false
    last = nil
    m.stopUpdatingLocation()
    m.allowsBackgroundLocationUpdates = false
    Bell.shared.take(Way.note)
  }

  func locationManager(_ c: CLLocationManager, didFailWithError e: Error) {
    if (e as? CLError)?.code == .denied { end() }
  }

  func locationManager(_ c: CLLocationManager, didUpdateLocations all: [CLLocation]) {
    guard running else { return }
    if Date() > until { return end() }
    guard let l = all.last, l.horizontalAccuracy >= 0, l.horizontalAccuracy < 300, -l.timestamp.timeIntervalSinceNow < 60 else { return }
    last = l
    guard Date().timeIntervalSince(took) >= 120 else { return }
    took = Date()
    let kmh = l.speed >= 0 ? l.speed * 3.6 : Double.nan
    if kmh > 250 { flew = true }
    // Landed: it was fast, and now it is slow three times, minutes apart.
    slow = flew && kmh < 60 ? slow + 1 : 0
    if kmh > 180 || kmh.isNaN && l.verticalAccuracy > 0 && l.altitude > 2800 {
      var a = Way.read()
      a.append([key, [l.coordinate.latitude, l.coordinate.longitude, Int(l.timestamp.timeIntervalSince1970),
        kmh.isNaN ? NSNull() : kmh as Any, l.verticalAccuracy > 0 ? l.altitude as Any : NSNull()] as [Any]])
      if let d = try? JSONSerialization.data(withJSONObject: a) { Locked.keep("way", d) }
    }
    if slow >= 3 { end() }
  }

  private static func read() -> [[Any]] {
    Locked.kept("way").flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [[Any]] ?? []
  }

  /// Hands the places to the app, which keeps them with the trip from then on.
  func take() -> String {
    guard let d = Locked.kept("way") else { return "[]" }
    Locked.drop("way")
    return String(data: d, encoding: .utf8) ?? "[]"
  }
}
