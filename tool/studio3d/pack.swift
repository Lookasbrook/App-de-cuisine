// Turns "room with X" renders into see-through layers over the empty room, packed in one atlas per X.
import AppKit

struct Pixels {
  let w: Int, h: Int
  var d: [UInt8]
  init(_ path: String) {
    let img = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: path)))!.cgImage!
    w = img.width; h = img.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    buf.withUnsafeMutableBytes { p in
      CGContext(data: p.baseAddress, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    }
    d = buf
  }
}

/// What changed between two renders. Pure darkening becomes a black veil (a shadow), so layers stack in any combination.
func layer(_ base: Pixels, _ with: Pixels) -> (px: [UInt8], x: Int, y: Int, w: Int, h: Int) {
  let W = base.w, H = base.h
  var out = [UInt8](repeating: 0, count: W * H * 4)
  var x0 = W, y0 = H, x1 = -1, y1 = -1
  for y in 0..<H { for x in 0..<W {
    let k = (y * W + x) * 4
    let b = (0..<3).map { Double(base.d[k + $0]) }, a = (0..<3).map { Double(with.d[k + $0]) }
    let diff = max(abs(a[0] - b[0]), abs(a[1] - b[1]), abs(a[2] - b[2]))
    if diff < 4 { continue }
    let r = (0..<3).map { a[$0] / max(b[$0], 1) }, lo = r.min()!, hi = r.max()!
    if hi <= 1.0, hi - lo < 0.05, lo > 0.55 {
      out[k + 3] = UInt8((1 - (r[0] + r[1] + r[2]) / 3) * 255)
    } else {
      let alpha = min(1, (diff - 3) / 9)
      // Un-mix so that the faint edge does not double.
      for c in 0..<3 { out[k + c] = UInt8(min(255, max(0, (a[c] - b[c] * (1 - alpha)) / alpha))) }
      out[k + 3] = UInt8(alpha * 255)
    }
    if out[k + 3] > 5 { x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y) }
  } }
  if x1 < 0 { return ([0, 0, 0, 0], 0, 0, 1, 1) }
  let w = x1 - x0 + 1, h = y1 - y0 + 1
  var crop = [UInt8](repeating: 0, count: w * h * 4)
  for y in 0..<h { for i in 0..<(w * 4) { crop[y * w * 4 + i] = out[((y + y0) * W + x0) * 4 + i] } }
  return (crop, x0, y0, w, h)
}

/// Lays the crops out in rows and returns, for each, its place in the atlas and in the picture.
func pack(_ name: String, _ pairs: [(String, String)], _ dir: String) -> String {
  var crops = [(px: [UInt8], x: Int, y: Int, w: Int, h: Int)](repeating: ([], 0, 0, 0, 0), count: pairs.count)
  let lock = NSLock()
  DispatchQueue.concurrentPerform(iterations: pairs.count) { i in
    let c = layer(Pixels(pairs[i].0), Pixels(pairs[i].1)); lock.lock(); crops[i] = c; lock.unlock()
  }
  let maxW = 1600
  var x = 0, y = 0, row = 0, width = 0, places: [(Int, Int)] = []
  for c in crops {
    if x + c.w > maxW { x = 0; y += row + 2; row = 0 }
    places.append((x, y)); x += c.w + 2; row = max(row, c.h); width = max(width, x)
  }
  let height = y + row
  var px = [UInt8](repeating: 0, count: width * height * 4)
  for (c, p) in zip(crops, places) { for yy in 0..<c.h { for i in 0..<(c.w * 4) { px[((p.1 + yy) * width + p.0) * 4 + i] = c.px[yy * c.w * 4 + i] } } }
  save(px, width, height, "\(dir)/atlas_\(name).png")
  return "  '\(name)': [\n" + zip(crops, places).map { c, p in "    [\(p.0), \(p.1), \(c.x), \(c.y), \(c.w), \(c.h)]," }.joined(separator: "\n") + "\n  ],\n"
}

func packAll(_ dir: String) {
  var s = "\n/// Layers drawn over the empty room, one per frame: x, y in the atlas, then x, y, width, height in the picture.\nconst kitchenLayers = <String, List<List<int>>>{\n"
  for t in slots { s += pack(t.id, (0..<frames).map { ("\(dir)/f\($0).png", "\(dir)/t_\(t.id)_\($0).png") }, dir) }
  s += "};\n\n/// The same for each door, from ajar to open, on its focus frame.\nconst kitchenDoors = <String, List<List<int>>>{\n"
  for (z, i) in focus.sorted(by: { $0.key < $1.key }) where z != "epices" { s += pack("porte_\(z)", (1...6).map { ("\(dir)/f\(i).png", "\(dir)/d_\(z)_\($0).png") }, dir) }
  s += "};\n\nconst kitchenPictureWidth = \(aspect.w);"
  print(s)
}
