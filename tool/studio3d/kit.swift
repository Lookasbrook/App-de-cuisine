// Offline 3D studio: SceneKit + many jittered passes averaged in linear light = soft shadows, ambient occlusion and
// antialiasing close to a path tracer, with nothing to install. See tool/studio3d/README.md.
import AppKit
import Metal
import SceneKit
import simd

typealias V = SCNVector3
func rgb(_ hex: Int) -> NSColor {
  NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func mat(_ hex: Int, _ rough: CGFloat = 0.55, metal: CGFloat = 0, coat: CGFloat = 0) -> SCNMaterial {
  let m = SCNMaterial()
  m.lightingModel = .physicallyBased
  m.diffuse.contents = rgb(hex)
  m.roughness.contents = rough
  m.metalness.contents = metal
  if coat > 0 { m.clearCoat.contents = coat; m.clearCoatRoughness.contents = 0.08 }
  return m
}
func image(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> CGImage {
  let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  draw(c)
  return c.makeImage()!
}
func texture(_ img: CGImage, _ rough: CGFloat, _ sx: CGFloat = 1, _ sy: CGFloat = 1) -> SCNMaterial {
  let m = mat(0xffffff, rough)
  m.diffuse.contents = img
  m.diffuse.wrapS = .repeat; m.diffuse.wrapT = .repeat
  m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 16
  m.diffuse.contentsTransform = SCNMatrix4MakeScale(sx, sy, 1)
  return m
}

struct Rand: RandomNumberGenerator {
  var s: UInt64
  mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; var x = s; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; x ^= x >> 33; return x }
  mutating func f(_ a: Double = 0, _ b: Double = 1) -> Double { a + (b - a) * Double(next() >> 11) / Double(1 << 53) }
}

extension SCNNode {
  @discardableResult func at(_ x: Double, _ y: Double, _ z: Double) -> SCNNode { position = V(x, y, z); return self }
  @discardableResult func rot(_ x: Double, _ y: Double, _ z: Double) -> SCNNode { eulerAngles = V(x, y, z); return self }
  @discardableResult func add(_ n: SCNNode...) -> SCNNode { n.forEach(addChildNode); return self }
}
/// A box whose origin is the middle of its base.
func box(_ w: Double, _ h: Double, _ d: Double, _ m: SCNMaterial, r: Double = 0.006) -> SCNNode {
  let g = SCNBox(width: w, height: h, length: d, chamferRadius: min(r, min(w, min(h, d)) / 2))
  g.chamferSegmentCount = 10
  g.materials = [m]
  let n = SCNNode(geometry: g)
  n.pivot = SCNMatrix4MakeTranslation(0, -h / 2, 0)
  return n
}
func cyl(_ r: Double, _ h: Double, _ m: SCNMaterial) -> SCNNode {
  let g = SCNCylinder(radius: r, height: h); g.radialSegmentCount = 72; g.materials = [m]
  let n = SCNNode(geometry: g); n.pivot = SCNMatrix4MakeTranslation(0, -h / 2, 0); return n
}
func ball(_ r: Double, _ m: SCNMaterial) -> SCNNode {
  let g = SCNSphere(radius: r); g.segmentCount = 48; g.materials = [m]; return SCNNode(geometry: g)
}
func torus(_ r: Double, _ t: Double, _ m: SCNMaterial) -> SCNNode {
  let g = SCNTorus(ringRadius: r, pipeRadius: t); g.ringSegmentCount = 72; g.pipeSegmentCount = 20; g.materials = [m]; return SCNNode(geometry: g)
}
func capsule(_ r: Double, _ h: Double, _ m: SCNMaterial) -> SCNNode {
  let g = SCNCapsule(capRadius: r, height: h); g.materials = [m]; return SCNNode(geometry: g)
}
/// Turns a profile (radius, height) around the vertical axis. Repeat a point to make a sharp edge.
func lathe(_ p: [(Double, Double)], _ m: SCNMaterial, sx: Double = 1, sz: Double = 1, seg: Int = 80) -> SCNNode {
  // Catmull-Rom between points for soft shapes.
  var q: [(Double, Double)] = []
  for i in 0..<(p.count - 1) {
    let a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min(p.count - 1, i + 2)]
    if b == c { continue }
    let a2 = a == b ? b : a, d2 = d == c ? c : d
    for k in 0..<8 {
      let t = Double(k) / 8, t2 = t * t, t3 = t2 * t
      func cr(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double { 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (3 * b - a - 3 * c + d) * t3) }
      q.append((max(0, cr(a2.0, b.0, c.0, d2.0)), cr(a2.1, b.1, c.1, d2.1)))
    }
  }
  q.append(p.last!)
  var v: [V] = [], n: [V] = [], idx: [Int32] = []
  for (i, s) in q.enumerated() {
    let a = q[max(0, i - 1)], b = q[min(q.count - 1, i + 1)]
    var nr = b.1 - a.1, ny = -(b.0 - a.0); let l = max(1e-9, (nr * nr + ny * ny).squareRoot()); nr /= l; ny /= l
    for j in 0...seg {
      let t = Double(j) / Double(seg) * 2 * .pi
      v.append(V(s.0 * cos(t) * sx, s.1, s.0 * sin(t) * sz)); n.append(V(nr * cos(t) / sx, ny, nr * sin(t) / sz))
    }
  }
  let w = Int32(seg + 1)
  for i in 0..<Int32(q.count - 1) { for j in 0..<Int32(seg) {
    let a = i * w + j, b = a + 1, c = a + w, d = c + 1
    idx += [a, c, b, b, c, d]
  } }
  let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: n)], elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
  m.isDoubleSided = true
  g.materials = [m]
  return SCNNode(geometry: g)
}

// ---------------------------------------------------------------------------

struct Shot {
  var eye: simd_double3
  var target: simd_double3
  var fov: Double  // vertical, degrees
  var width: Int, height: Int

  func basis() -> (r: simd_double3, u: simd_double3, f: simd_double3) {
    let f = normalize(target - eye), r = normalize(cross(f, simd_double3(0, 1, 0)))
    return (r, cross(r, f), f)
  }
  /// Position in the picture, 0...1 from the top left.
  func project(_ p: simd_double3) -> (Double, Double) {
    let (r, u, f) = basis(), d = p - eye, z = dot(d, f), k = 1 / tan(fov * .pi / 360)
    return (0.5 + dot(d, r) * k / z / 2 * Double(height) / Double(width), 0.5 - dot(d, u) * k / z / 2)
  }
}

final class Studio {
  let device = MTLCreateSystemDefaultDevice()!
  let queue: MTLCommandQueue
  let renderer: SCNRenderer
  let scene = SCNScene()
  let cam = SCNNode()
  var key = SCNNode(), sky: [SCNNode] = []
  var keyDirection = simd_double3(-0.75, 1.05, 0.62)
  var keySpread = 0.16, keyPower = 2300.0, skyPower = 1700.0

  init(extent: Double) {
    queue = device.makeCommandQueue()!
    renderer = SCNRenderer(device: device, options: nil)
    renderer.scene = scene
    renderer.pointOfView = cam
    cam.camera = SCNCamera()
    scene.rootNode.addChildNode(cam)
    func light(_ c: NSColor) -> SCNNode {
      let l = SCNLight(); l.type = .directional; l.color = c; l.castsShadow = true
      l.shadowMapSize = CGSize(width: 2048, height: 2048); l.shadowMode = .forward; l.shadowRadius = 1.2; l.shadowSampleCount = 4
      l.orthographicScale = extent; l.zNear = 0.1; l.zFar = 40; l.shadowBias = 1.5; l.shadowColor = NSColor.black
      l.automaticallyAdjustsShadowProjection = false
      let n = SCNNode(); n.light = l; scene.rootNode.addChildNode(n); return n
    }
    key = light(rgb(0xfff0d8))
    sky = (0..<3).map { _ in light(rgb(0xf6f4ff)) }
    // What shiny things reflect: a warm room with two soft windows.
    scene.lightingEnvironment.contents = image(1024, 512) { c in
      let g = CGGradient(colorsSpace: nil, colors: [rgb(0xfffaf2).cgColor, rgb(0xd8cfc2).cgColor, rgb(0x6d6256).cgColor] as CFArray, locations: [0, 0.5, 1])!
      c.drawLinearGradient(g, start: CGPoint(x: 0, y: 512), end: .zero, options: [])
      c.setShadow(offset: .zero, blur: 24, color: NSColor.white.cgColor)
      c.setFillColor(NSColor.white.cgColor)
      for x in [150, 215, 640, 705] { c.fill(CGRect(x: x, y: 285, width: 52, height: 140)) }
      c.setFillColor(rgb(0x3c352e).cgColor)
      c.setShadow(offset: .zero, blur: 0)
      for x in [420, 900] { c.fill(CGRect(x: x, y: 230, width: 26, height: 190)) }
    }
    scene.lightingEnvironment.intensity = 0.95
  }

  private func aim(_ n: SCNNode, _ dir: simd_double3, _ center: simd_double3) {
    let p = center + normalize(dir) * 12
    n.simdPosition = simd_float3(p)
    n.simdLook(at: simd_float3(center), up: abs(normalize(dir).y) > 0.99 ? simd_float3(1, 0, 0) : simd_float3(0, 1, 0), localFront: simd_float3(0, 0, -1))
  }

  /// Linear RGBA, averaged over `passes`.
  func render(_ shot: Shot, passes: Int, center: simd_double3, clear: MTLClearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)) -> [Float] {
    let w = shot.width, h = shot.height
    let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
    td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
    let color = device.makeTexture(descriptor: td)!
    let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: w, height: h, mipmapped: false)
    dd.usage = .renderTarget; dd.storageMode = .private
    let depth = device.makeTexture(descriptor: dd)!
    var sum = [Float](repeating: 0, count: w * h * 4)
    var raw = [Float16](repeating: 0, count: w * h * 4)
    var rnd = Rand(s: 7)
    let (r, u, f) = shot.basis()
    let m = simd_float4x4(simd_float4(simd_float3(r), 0), simd_float4(simd_float3(u), 0), simd_float4(simd_float3(-f), 0), simd_float4(simd_float3(shot.eye), 1))
    cam.simdTransform = m
    let k = 1 / tan(shot.fov * .pi / 360), n = 0.5, far = 60.0
    for i in 0..<passes {
      // Sub-pixel jitter = antialiasing.
      let jx = (rnd.f() - 0.5) * 2 / Double(w), jy = (rnd.f() - 0.5) * 2 / Double(h)
      var p = simd_float4x4()
      p.columns = (simd_float4(Float(k * Double(h) / Double(w)), 0, 0, 0), simd_float4(0, Float(k), 0, 0),
                   simd_float4(Float(jx), Float(jy), Float(-(far + n) / (far - n)), -1), simd_float4(0, 0, Float(-2 * far * n / (far - n)), 0))
      cam.camera!.projectionTransform = SCNMatrix4(p)
      let kd = normalize(keyDirection)
      let t = normalize(cross(kd, simd_double3(0, 1, 0))), b = cross(kd, t)
      let a = rnd.f(0, 2 * .pi), q = rnd.f().squareRoot() * keySpread
      aim(key, kd + t * cos(a) * q + b * sin(a) * q, center)
      key.light!.intensity = keyPower
      for (j, s) in sky.enumerated() {
        // Cosine-weighted over the hemisphere, stratified.
        let u1 = (Double(i * sky.count + j) + rnd.f()) / Double(passes * sky.count), ph = rnd.f(0, 2 * .pi)
        let sr = u1.squareRoot() * 0.97
        aim(s, simd_double3(sr * cos(ph), (1 - sr * sr).squareRoot(), sr * sin(ph)), center)
        s.light!.intensity = skyPower / Double(sky.count)
      }
      SCNTransaction.flush()
      let pd = MTLRenderPassDescriptor()
      pd.colorAttachments[0].texture = color; pd.colorAttachments[0].loadAction = .clear; pd.colorAttachments[0].clearColor = clear; pd.colorAttachments[0].storeAction = .store
      pd.depthAttachment.texture = depth; pd.depthAttachment.loadAction = .clear; pd.depthAttachment.clearDepth = 1; pd.depthAttachment.storeAction = .dontCare
      let cb = queue.makeCommandBuffer()!
      renderer.render(atTime: 0, viewport: CGRect(x: 0, y: 0, width: w, height: h), commandBuffer: cb, passDescriptor: pd)
      cb.commit(); cb.waitUntilCompleted()
      raw.withUnsafeMutableBytes { color.getBytes($0.baseAddress!, bytesPerRow: w * 8, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0) }
      sum.withUnsafeMutableBufferPointer { s in raw.withUnsafeBufferPointer { r in for x in 0..<s.count { s[x] += Float(r[x]) } } }
    }
    let inv = 1 / Float(passes)
    for x in 0..<sum.count { sum[x] *= inv }
    return sum
  }
}

/// Soft filmic curve, then sRGB.
func tone(_ x: Float, _ exposure: Float) -> Float {
  let v = max(0, x * exposure)
  let c = (v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14)
  let s = min(1, max(0, c))
  return s <= 0.0031308 ? 12.92 * s : 1.055 * pow(s, 1 / 2.4) - 0.055
}
func save(_ px: [UInt8], _ w: Int, _ h: Int, _ path: String) {
  let p = CGDataProvider(data: Data(px) as CFData)!
  let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: p, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
  try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
