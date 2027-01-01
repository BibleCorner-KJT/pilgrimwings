// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import CoreML
import Foundation
import ImageIO
import Vision

enum Words {
  /// The way that worked here last time.
  private static var first = 0

  /// On the processor alone.
  private static func slow(_ q: VNRecognizeTextRequest) {
    if #available(iOS 17, macOS 14, *) {
      if let all = try? q.supportedComputeStageDevices {
        for (stage, l) in all {
          if let c = l.first(where: { if case .cpu = $0 { return true } else { return false } }) { q.setComputeDevice(c, for: stage) }
        }
      }
    } else {
      q.usesCPUOnly = true
    }
  }

  /// Printed words in a picture, read on the device itself, row by row from the top.
  static func read(_ d: Data) -> String {
    guard let s = CGImageSourceCreateWithData(d as CFData, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return "" }
    // First the best way. Some older Macs cannot go it on their graphics chip: then the processor does it, and at last the plain way.
    var found: [VNRecognizedTextObservation] = []
    for turn in first..<3 {
      let q = VNRecognizeTextRequest()
      q.recognitionLevel = turn < 2 ? .accurate : .fast
      if turn > 0 { slow(q) }
      // Codes and names are no words: nothing is corrected.
      q.usesLanguageCorrection = false
      q.recognitionLanguages = ["en-US"]
      do {
        try VNImageRequestHandler(cgImage: i, options: [:]).perform([q])
        found = q.results ?? []
        // Such a chip may also say nothing at all, without a word about it.
        if !found.isEmpty {
          if turn > 0 { first = turn }
          break
        }
      } catch {
        NSLog("PilgrimWings: reading words, way %d: %@", turn, error.localizedDescription)
      }
    }
    var rows: [[(CGRect, String)]] = []
    for o in found.sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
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
