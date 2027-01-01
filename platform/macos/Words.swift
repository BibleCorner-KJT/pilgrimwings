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

  /// The longer side of a picture file, 0 when it is none.
  static func size(_ d: Data) -> Int {
    guard let s = CGImageSourceCreateWithData(d as CFData, nil), let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any] else { return 0 }
    return max((p[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0, (p[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0)
  }

  /// Its colours on white paper, upright, with the longer side as long as asked for: drawn by the processor alone.
  static func pixels(_ d: Data, _ most: Int) -> (Data, Int, Int)? {
    guard most > 0, most <= 8000, let s = CGImageSourceCreateWithData(d as CFData, nil),
      let small = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: most] as CFDictionary)
    else { return nil }
    // A thumbnail never grows, so small pictures are made larger here.
    let k = Double(most) / Double(max(small.width, small.height)), w = max(1, Int((Double(small.width) * k).rounded())), h = max(1, Int((Double(small.height) * k).rounded()))
    var out = Data(count: w * h * 4)
    let ok = out.withUnsafeMutableBytes { p -> Bool in
      guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
      let r = CGRect(x: 0, y: 0, width: w, height: h)
      c.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
      c.fill(r)
      c.interpolationQuality = .high
      c.draw(small, in: r)
      return true
    }
    return ok ? (out, w, h) : nil
  }
}
