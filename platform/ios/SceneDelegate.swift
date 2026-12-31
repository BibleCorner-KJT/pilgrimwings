// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import Flutter
import UIKit

/// Takes tickets that another app hands over, and covers the picture of the app while it is locked.
class SceneDelegate: FlutterSceneDelegate {
  private var cover: UIView?

  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: options)
    Native.shared.take(options.urlContexts)
  }

  override func scene(_ scene: UIScene, openURLContexts c: Set<UIOpenURLContext>) {
    let files = c.filter { $0.url.isFileURL }
    Native.shared.take(files)
    let rest = c.subtracting(files)
    if !rest.isEmpty { super.scene(scene, openURLContexts: rest) }
  }

  override func sceneWillResignActive(_ scene: UIScene) {
    super.sceneWillResignActive(scene)
    guard Native.shared.hidden, cover == nil, let w = window else { return }
    let v = UIView(frame: w.bounds)
    v.backgroundColor = UIColor(red: 0.04, green: 0.12, blue: 0.29, alpha: 1)
    v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    w.addSubview(v)
    cover = v
  }

  override func sceneDidBecomeActive(_ scene: UIScene) {
    super.sceneDidBecomeActive(scene)
    cover?.removeFromSuperview()
    cover = nil
  }

  override func sceneDidEnterBackground(_ scene: UIScene) {
    Native.shared.away()
    super.sceneDidEnterBackground(scene)
  }
}
