// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import Foundation
import ImageIO
import Vision

enum Words {
  /// Printed words in a picture, read on the device itself, row by row from the top.
  static func read(_ d: Data) -> String {
    guard let s = CGImageSourceCreateWithData(d as CFData, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return "" }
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
