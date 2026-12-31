// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// Keys that live in the keychain of this one phone and never leave it, also not in a backup.
enum Locked {
  private static func query(_ name: String) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "today.knowingjesus.pilgrimwings", kSecAttrAccount as String: name]
  }

  struct Refused: Error { let code: OSStatus }

  private static func key() throws -> SymmetricKey {
    var q = query("device")
    q[kSecReturnData as String] = true
    var out: AnyObject?
    let s = SecItemCopyMatching(q as CFDictionary, &out)
    if s == errSecSuccess, let d = out as? Data { return SymmetricKey(data: d) }
    // Only when there is none: a phone that is still locked must not make a second key.
    guard s == errSecItemNotFound else { throw Refused(code: s) }
    let k = SymmetricKey(size: .bits256)
    var n = query("device")
    n[kSecValueData as String] = k.withUnsafeBytes { Data($0) }
    n[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    let a = SecItemAdd(n as CFDictionary, nil)
    guard a == errSecSuccess else { throw Refused(code: a) }
    return k
  }

  static func lock(_ d: Data) throws -> Data { try AES.GCM.seal(d, using: key()).combined! }
  static func open(_ d: Data) throws -> Data { try AES.GCM.open(AES.GCM.SealedBox(combined: d), using: key()) }

  static func fingerThere() -> Bool {
    LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
  }

  /// The phone itself opens this only for a face or finger that it knows now. A new one makes it worthless.
  static func fingerLock(_ d: Data) throws {
    guard let c = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .biometryCurrentSet, nil) else {
      throw Refused(code: errSecParam)
    }
    SecItemDelete(query("finger") as CFDictionary)
    var n = query("finger")
    n[kSecValueData as String] = d
    n[kSecAttrAccessControl as String] = c
    let s = SecItemAdd(n as CFDictionary, nil)
    guard s == errSecSuccess else { throw Refused(code: s) }
  }

  /// Answers on the main thread with the key, or "changed" or "cancel".
  static func fingerOpen(_ title: String, _ no: String, _ then: @escaping (Data?, String) -> Void) {
    let c = LAContext()
    c.localizedReason = title
    c.localizedCancelTitle = no
    c.localizedFallbackTitle = ""
    var q = query("finger")
    q[kSecReturnData as String] = true
    q[kSecUseAuthenticationContext as String] = c
    DispatchQueue.global(qos: .userInitiated).async {
      var out: AnyObject?
      let s = SecItemCopyMatching(q as CFDictionary, &out)
      DispatchQueue.main.async {
        if s == errSecSuccess, let d = out as? Data { then(d, "") } else { then(nil, s == errSecItemNotFound ? "changed" : "cancel") }
      }
    }
  }

  static func forget() {
    SecItemDelete(query("device") as CFDictionary)
    SecItemDelete(query("finger") as CFDictionary)
  }

  /// A small locked file that only this app can read.
  private static func file(_ name: String) throws -> URL {
    let d = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    return d.appendingPathComponent(name + ".kept")
  }

  static func keep(_ name: String, _ d: Data) {
    guard let f = try? file(name), let b = try? lock(d) else { return }
    try? b.write(to: f, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }

  static func kept(_ name: String) -> Data? {
    guard let f = try? file(name), let b = try? Data(contentsOf: f) else { return nil }
    return try? open(b)
  }

  static func drop(_ name: String) {
    if let f = try? file(name) { try? FileManager.default.removeItem(at: f) }
  }
}
