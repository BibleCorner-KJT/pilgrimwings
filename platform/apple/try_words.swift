import CoreML
import Foundation
import ImageIO
import Vision

func read(_ i: CGImage, _ rev: Int, _ fast: Bool, _ cpu: Int) -> String {
  let q = VNRecognizeTextRequest()
  q.revision = rev
  q.recognitionLevel = fast ? .fast : .accurate
  q.usesLanguageCorrection = false
  q.recognitionLanguages = ["en-US"]
  if cpu == 1 { q.usesCPUOnly = true }
  if cpu == 2, #available(macOS 14, *), let all = try? q.supportedComputeStageDevices {
    for (s, l) in all { for c in l { if case .cpu = c { q.setComputeDevice(c, for: s) } } }
  }
  do { try VNImageRequestHandler(cgImage: i, options: [:]).perform([q]) } catch { return "ERROR \(error.localizedDescription)" }
  let l = (q.results ?? []).compactMap { $0.topCandidates(1).first?.string }
  return "\(l.count) lines: " + l.prefix(8).joined(separator: " | ")
}
setbuf(stdout, nil)
print("revisions", VNRecognizeTextRequest.supportedRevisions.map { $0 })
if #available(macOS 14, *), let all = try? VNRecognizeTextRequest().supportedComputeStageDevices { print("devices", all) }
for f in CommandLine.arguments.dropFirst() {
  let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: f) as CFURL, nil)!, i = CGImageSourceCreateImageAtIndex(s, 0, nil)!
  // The same picture as plain eight bit colours.
  let c = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height))
  let j = c.makeImage()!
  print("==", f, i.width, i.height)
  for (n, p) in [("as it is", i), ("plain", j)] {
    for rev in VNRecognizeTextRequest.supportedRevisions { for fast in [false, true] { for cpu in 0...2 {
      let t = Date(); let r = read(p, rev, fast, cpu)
      print(n, "rev", rev, fast ? "fast" : "accurate", "cpu", cpu, String(format: "%.1fs", Date().timeIntervalSince(t)), r)
    } } }
  }
}
