// The kitchen itself: an L-shaped room seen like a doll's house. x to the right, z towards the viewer, metres.
import AppKit
import SceneKit
import simd

/// The furniture people can open, as boxes used both to draw the hot zones and to aim the camera.
let zoneBoxes: [(id: String, lo: simd_double3, hi: simd_double3)] = [
  ("frigo", simd_double3(2.86, 0.78, 0.0), simd_double3(3.62, 2.02, 0.74)),
  ("congelateur", simd_double3(2.86, 0.06, 0.0), simd_double3(3.62, 0.76, 0.74)),
  ("garde_manger", simd_double3(0.0, 0.08, 2.08), simd_double3(0.62, 2.12, 3.1)),
  ("epices", simd_double3(0.28, 1.36, 0.0), simd_double3(1.12, 1.86, 0.2)),
]
/// Where each small appliance stands: x, y, z, turn.
let slots: [(id: String, x: Double, y: Double, z: Double, turn: Double)] = [
  ("micro_ondes", 0.88, 0.925, 0.33, 0), ("grille_pain", 0.33, 0.925, 1.86, .pi / 2), ("mixeur", 2.68, 0.925, 0.36, 0.2),
  ("air_fryer", 2.24, 0.925, 0.35, 0.1),
  ("mijoteuse", 1.78, 0.945, 2.3, 0.25), ("riz_cuiseur", 2.2, 0.945, 2.2, 0.3), ("autocuiseur", 2.6, 0.945, 2.32, 0.3), ("robot", 2.98, 0.945, 2.2, 0.35),
]

func woodFloor() -> SCNMaterial {
  var r = Rand(s: 11)
  let img = image(2048, 2048) { c in
    let tones = [0xc59867, 0xbb8d5c, 0xcda171, 0xb58655, 0xc29463]
    for row in 0..<16 {
      var x = -r.f(0, 500)
      while x < 2048 {
        let len = r.f(420, 760), y = Double(row) * 128, base = rgb(tones[Int(r.f(0, 4.99))])
        c.setFillColor(base.cgColor); c.fill(CGRect(x: x, y: y, width: len, height: 128))
        for _ in 0..<26 {
          let yy = y + r.f(3, 125); c.setStrokeColor(rgb(0x8a5f38).withAlphaComponent(r.f(0.03, 0.13)).cgColor); c.setLineWidth(r.f(0.6, 2.4))
          c.move(to: CGPoint(x: x + 3, y: yy)); c.addCurve(to: CGPoint(x: x + len - 3, y: yy + r.f(-7, 7)), control1: CGPoint(x: x + len * 0.3, y: yy + r.f(-9, 9)), control2: CGPoint(x: x + len * 0.7, y: yy + r.f(-9, 9))); c.strokePath()
        }
        c.setFillColor(rgb(0x6d4a2b).withAlphaComponent(0.55).cgColor); c.fill(CGRect(x: x, y: y, width: 2.5, height: 128)); c.fill(CGRect(x: x, y: y, width: len, height: 2.5))
        x += len
      }
    }
  }
  return texture(img, 0.42)
}
func tiles(_ cols: Int, _ rows: Int) -> SCNMaterial {
  var r = Rand(s: 5)
  let s = 64
  let img = image(cols * s, rows * s) { c in
    c.setFillColor(rgb(0xe9e2d4).cgColor); c.fill(CGRect(x: 0, y: 0, width: cols * s, height: rows * s))
    for y in 0..<rows { for x in 0..<cols {
      let k = r.f(-0.045, 0.045)
      c.setFillColor(NSColor(srgbRed: 0.955 + k, green: 0.93 + k, blue: 0.875 + k * 1.3, alpha: 1).cgColor)
      c.addPath(CGPath(roundedRect: CGRect(x: Double(x * s) + 1.8, y: Double(y * s) + 1.8, width: Double(s) - 3.6, height: Double(s) - 3.6), cornerWidth: 5, cornerHeight: 5, transform: nil)); c.fillPath()
    } }
  }
  return texture(img, 0.16)
}
func marble() -> SCNMaterial {
  var r = Rand(s: 23)
  let img = image(1024, 1024) { c in
    c.setFillColor(rgb(0xf6f3ee).cgColor); c.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    for _ in 0..<26 {
      var p = CGPoint(x: r.f(-100, 1100), y: r.f(-100, 1100)); let dir = r.f(0.5, 1.1)
      c.setStrokeColor(rgb(0xa79f94).withAlphaComponent(r.f(0.06, 0.24)).cgColor); c.setLineWidth(r.f(0.8, 5)); c.setLineCap(.round); c.setLineJoin(.round)
      c.move(to: p)
      for _ in 0..<14 { let a = dir + r.f(-0.7, 0.7), l = r.f(30, 90); p = CGPoint(x: p.x + cos(a) * l, y: p.y + sin(a) * l); c.addLine(to: p) }
      c.strokePath()
    }
  }
  return texture(img, 0.14)
}

/// A shaker cabinet front (door or drawer), centred on its base, facing +z.
func front(_ w: Double, _ h: Double, _ m: SCNMaterial, handle: String) -> SCNNode {
  let n = SCNNode()
  let g = 0.055
  n.add(box(w, h, 0.016, m, r: 0.003))
  for s in [-1.0, 1] { n.add(box(g, h, 0.012, m, r: 0.003).at(s * (w - g) / 2, 0, 0.011)) }
  n.add(box(w, g, 0.012, m, r: 0.003).at(0, 0, 0.011), box(w, g, 0.012, m, r: 0.003).at(0, h - g, 0.011))
  let b = Look.brass()
  switch handle {
  case "top": n.add(cyl(0.006, min(0.16, w * 0.45), b).rot(0, 0, .pi / 2).at(min(0.08, w * 0.225), h - g / 2, 0.042), ball(0.007, b).at(-min(0.07, w * 0.2), h - g / 2, 0.028), ball(0.007, b).at(min(0.07, w * 0.2), h - g / 2, 0.028))
  case "left", "right":
    let x = (handle == "left" ? -1.0 : 1) * (w - g) / 2, y = h > 1.2 ? h * 0.44 : h - 0.24
    n.add(cyl(0.006, 0.17, b).at(x, y, 0.042), ball(0.007, b).at(x, y + 0.02, 0.028), ball(0.007, b).at(x, y + 0.15, 0.028))
  default: break
  }
  return n
}
func jar(_ r: Double, _ h: Double, _ fill: Int, level: Double = 0.8, lid: SCNMaterial = Look.wood()) -> SCNNode {
  let n = SCNNode()
  n.add(cyl(r * 0.9, h * level, mat(fill, 0.8)).at(0, 0.004, 0), cyl(r, h, Look.glass(0xeaf2f0, 0.3)), cyl(r * 1.02, h * 0.16, lid).at(0, h, 0))
  return n
}
func plant(_ s: Double, pot c: Int = 0xc8704a) -> SCNNode {
  let n = SCNNode(); var r = Rand(s: 77)
  n.add(lathe([(0, 0), (0.07, 0), (0.07, 0), (0.095, 0.15), (0.1, 0.16), (0.09, 0.165), (0.08, 0.14), (0, 0.14)], mat(c, 0.8)))
  for i in 0..<26 {
    let a = Double(i) * 2.4, l = r.f(0.13, 0.26), tilt = r.f(0.25, 1.15)
    let leaf = SCNNode()
    let g = ball(1, mat([0x3f7d4c, 0x2f6a45, 0x558f4f][i % 3], 0.5)); g.scale = V(0.026, l / 2, 0.006); g.position = V(0, l / 2, 0)
    leaf.add(g); leaf.position = V(0, 0.15, 0); leaf.eulerAngles = V(tilt * cos(a), a, tilt * sin(a)); n.add(leaf)
  }
  n.scale = V(s, s, s); return n
}
func bottle(_ h: Double, _ c: Int) -> SCNNode {
  let r = h * 0.14
  return SCNNode().add(lathe([(0, 0), (r, 0), (r, 0), (r * 1.02, h * 0.1), (r, h * 0.55), (r * 0.42, h * 0.76), (r * 0.38, h * 0.95), (r * 0.38, h * 0.95), (0, h * 0.95)], mat(c, 0.12, coat: 1)), cyl(r * 0.44, h * 0.08, Look.wood()).at(0, h * 0.93, 0))
}
func carton(_ h: Double, _ c: Int) -> SCNNode {
  SCNNode().add(box(h * 0.38, h * 0.8, h * 0.38, mat(c, 0.55), r: 0.004), box(h * 0.38, h * 0.1, h * 0.08, mat(0xffffff, 0.55), r: 0.003).at(0, h * 0.86, 0), box(h * 0.3, h * 0.14, h * 0.28, mat(0xffffff, 0.55), r: 0.02).at(0, h * 0.76, 0), box(h * 0.385, h * 0.2, h * 0.385, mat(0xffffff, 0.55), r: 0.002).at(0, h * 0.3, 0))
}

/// A woven basket: ridges all the way up.
func basket(_ r: Double, _ h: Double) -> SCNNode {
  let n = SCNNode(), rows = 9
  n.add(cyl(r * 0.9, h * 0.9, mat(0x8a5f36, 0.95)))
  for i in 0..<rows { let k = Double(i) / Double(rows - 1); n.add(torus(r * (0.86 + 0.14 * sin(k * 2.6)), h / Double(rows) * 0.62, mat(i % 3 == 1 ? 0x9a6c3f : 0xb98a55, 0.9)).at(0, h * (0.05 + 0.95 * k), 0)) }
  return n
}

struct Doors { var fridge = 0.0, freezer = 0.0, pantry = 0.0 }

func room(_ doors: Doors) -> SCNNode {
  let n = SCNNode()
  let wall = mat(0xf3e7d3, 0.95), wall2 = mat(0xefe0c8, 0.95), sage = mat(0x2f5f4d, 0.5), sageDark = mat(0x1d3f33, 0.7), stone = marble(), white = mat(0xfbf8f2, 0.6)
  let W = 3.9, D = 3.5, H = 2.42, t = 0.09
  // Shell
  n.add(box(W + t, 0.1, D + t, mat(0xe9dcc5, 0.9), r: 0.02).at((W - t) / 2, -0.1, (D - t) / 2))
  let floor = SCNNode(geometry: SCNPlane(width: W, height: D)); floor.geometry!.materials = [woodFloor()]; floor.rot(-.pi / 2, 0, 0).at(W / 2, 0.001, D / 2); n.add(floor)
  n.add(box(W + t, H, t, wall, r: 0.012).at((W - t) / 2, 0, -t / 2))
  // Left wall with a real window opening: the sun comes through it.
  let wz0 = 0.98, wz1 = 1.92, wy0 = 1.18, wy1 = 2.12
  n.add(box(t, H, wz0, wall2, r: 0.004).at(-t / 2, 0, wz0 / 2), box(t, H, D - wz1, wall2, r: 0.004).at(-t / 2, 0, (wz1 + D) / 2))
  n.add(box(t, wy0, wz1 - wz0, wall2, r: 0.002).at(-t / 2, 0, (wz0 + wz1) / 2), box(t, H - wy1, wz1 - wz0, wall2, r: 0.002).at(-t / 2, wy1, (wz0 + wz1) / 2))
  let fw = Look.wood()
  for z in [wz0 + 0.015, (wz0 + wz1) / 2, wz1 - 0.015] { n.add(box(0.05, wy1 - wy0, 0.03, fw, r: 0.004).at(-0.03, wy0, z)) }
  for y in [wy0, (wy0 + wy1) / 2 + 0.12, wy1 - 0.03] { n.add(box(0.05, 0.03, wz1 - wz0, fw, r: 0.004).at(-0.03, y, (wz0 + wz1) / 2)) }
  n.add(box(0.16, 0.03, wz1 - wz0 + 0.1, fw, r: 0.006).at(0.03, wy0 - 0.03, (wz0 + wz1) / 2))
  let sun = SCNNode(geometry: SCNPlane(width: wz1 - wz0, height: wy1 - wy0)); let sm = Look.glow(0xfff3da, 1.5); sm.isDoubleSided = true; sun.geometry!.materials = [sm]; sun.castsShadow = false
  sun.rot(0, .pi / 2, 0).at(-t - 0.01, (wy0 + wy1) / 2, (wz0 + wz1) / 2); n.add(sun)
  // Skirting
  n.add(box(W, 0.07, 0.015, white, r: 0.004).at(W / 2, 0, 0.008), box(0.015, 0.07, D, white, r: 0.004).at(0.008, 0, D / 2))

  // Base cabinets, back wall: corner to stove, stove to fridge. Left wall: corner to pantry.
  func base(_ x: Double, _ w: Double, _ doorsN: Int, drawer: Bool) -> SCNNode {
    let b = SCNNode()
    b.add(box(w, 0.78, 0.56, sage, r: 0.004).at(w / 2, 0.1, 0.28), box(w, 0.1, 0.5, sageDark, r: 0.002).at(w / 2, 0, 0.25))
    let dw = w / Double(doorsN)
    for i in 0..<doorsN {
      let cx = dw * (Double(i) + 0.5)
      if drawer { b.add(front(dw - 0.012, 0.17, sage, handle: "top").at(cx, 0.705, 0.566)) }
      b.add(front(dw - 0.012, drawer ? 0.585 : 0.765, sage, handle: i % 2 == 0 ? "right" : "left").at(cx, 0.11, 0.566))
    }
    b.position = V(x, 0, 0); return b
  }
  n.add(base(0.6, 0.66, 1, drawer: true), base(1.98, 0.84, 2, drawer: true), box(0.6, 0.78, 0.6, sage, r: 0.004).at(0.3, 0.1, 0.3))
  let left = SCNNode().add(base(0, 1.44, 3, drawer: true)); left.rot(0, .pi / 2, 0).at(0, 0, 2.06); n.add(left)
  // Worktops
  n.add(box(1.27, 0.04, 0.62, stone, r: 0.006).at(0.635, 0.885, 0.31), box(0.85, 0.04, 0.62, stone, r: 0.006).at(2.4, 0.885, 0.31), box(0.62, 0.04, 1.44, stone, r: 0.006).at(0.31, 0.885, 1.34))
  // Tiles
  let back = SCNNode(geometry: SCNPlane(width: 2.84, height: 0.64)); back.geometry!.materials = [tiles(36, 8)]; back.at(1.42, 1.245, 0.002); n.add(back)
  let side = SCNNode(geometry: SCNPlane(width: 2.06, height: 0.255)); side.geometry!.materials = [tiles(26, 3)]; side.rot(0, .pi / 2, 0).at(0.002, 1.05, 1.03); n.add(side)
  // Sink under the window
  n.add(box(0.4, 0.012, 0.56, Look.steel(), r: 0.004).at(0.33, 0.918, 1.32), box(0.34, 0.008, 0.5, mat(0x6f6c68, 0.35, metal: 0.8), r: 0.02).at(0.33, 0.924, 1.32))
  n.add(cyl(0.016, 0.2, Look.brass()).at(0.09, 0.925, 1.32)); let sp = torus(0.075, 0.011, Look.brass()).rot(.pi / 2, 0, 0).at(0.165, 1.12, 1.32); n.add(sp)
  // Range
  let r = SCNNode()
  r.add(box(0.7, 0.88, 0.58, mat(0xf3eadb, 0.32, coat: 0.6), r: 0.012).at(0, 0.02, 0.3), box(0.7, 0.03, 0.62, Look.glassDark(), r: 0.006).at(0, 0.9, 0.31))
  for x in [-0.27, -0.19, 0.19, 0.27] { r.add(knob(0.024, Look.brass()).at(x, 0.83, 0.595)) }
  r.add(box(0.17, 0.05, 0.006, Look.glassDark(), r: 0.006).at(0, 0.805, 0.592), digits("19:04", 0.03, 0xffc46b).at(0, 0.83, 0.597))
  r.add(box(0.66, 0.5, 0.03, mat(0xf3eadb, 0.32, coat: 0.6), r: 0.012).at(0, 0.25, 0.59), box(0.48, 0.27, 0.012, Look.dark(), r: 0.02).at(0, 0.32, 0.602))
  let win = Look.glow(0xff9a3a, 0.5); win.diffuse.contents = rgb(0x7a3510); r.add(box(0.44, 0.23, 0.004, win, r: 0.012).at(0, 0.34, 0.609))
  r.add(cyl(0.012, 0.56, Look.brass()).rot(0, 0, .pi / 2).at(0.28, 0.685, 0.655), box(0.66, 0.17, 0.02, mat(0xf3eadb, 0.32, coat: 0.6), r: 0.01).at(0, 0.055, 0.592))
  for (x, z) in [(-0.17, 0.17), (0.17, 0.17), (-0.17, 0.45), (0.17, 0.45)] { r.add(torus(0.085, 0.002, mat(0x9a9da0, 0.5)).at(x, 0.931, z)) }
  r.add(pot(0.12, 0.13, mat(0xb8462c, 0.3, coat: 0.8), 0xd98324).at(-0.17, 0.932, 0.2), pot(0.095, 0.05, Look.dark(), 0x6f9a3e).at(0.17, 0.932, 0.44))
  r.at(1.62, 0, 0); n.add(r)
  // Hood: a plaster chimney with a wooden lip
  n.add(lathe([(0.34, 0), (0.34, 0.0), (0.34, 0.1), (0.2, 0.34), (0.17, 0.72)], mat(0xf8f0e2, 0.9), sx: 1, sz: 0.62, seg: 4).at(1.62, 1.72, 0.2))
  n.add(box(0.72, 0.06, 0.46, fw, r: 0.008).at(1.62, 1.68, 0.23))
  // Spices: an open double shelf with a rail
  for y in [1.36, 1.62] { n.add(box(0.8, 0.025, 0.17, fw, r: 0.005).at(0.70, y, 0.09)) }
  for x in [0.36, 1.04] { n.add(box(0.02, 0.5, 0.02, Look.brass(), r: 0.003).at(x, 1.36, 0.02)) }
  let spice = [0xc0392b, 0xe39a1f, 0x7a8f3a, 0x8a5a2b, 0xd9c08a, 0xb5522a, 0x5f7a33, 0xe8b94a, 0x6e3b1e, 0xcfa15a, 0xa33a22, 0x99a35a]
  for i in 0..<6 { n.add(jar(0.043, 0.115, spice[i], level: 0.85 - 0.07 * Double(i % 3)).at(0.39 + 0.124 * Double(i), 1.385, 0.1)) }
  for i in 0..<5 { n.add(jar(0.05, 0.14, spice[i + 6], level: 0.8 - 0.1 * Double(i % 2), lid: Look.brass()).at(0.41 + 0.145 * Double(i), 1.645, 0.1)) }
  // Shelf on the corner side with plates and a plant
  n.add(box(0.8, 0.03, 0.22, fw, r: 0.005).at(2.4, 1.56, 0.12))
  for i in 0..<5 { n.add(lathe([(0, 0), (0.06, 0), (0.115, 0.012), (0.118, 0.016), (0.06, 0.006), (0, 0.006)], white).at(2.16, 1.59 + 0.013 * Double(i), 0.13)) }
  n.add(lathe([(0, 0), (0.04, 0), (0.075, 0.06), (0.078, 0.065), (0.07, 0.06), (0, 0.01)], mat(0xf0a030, 0.4, coat: 0.6)).at(2.38, 1.59, 0.13), bottle(0.26, 0x8a7a22).at(2.52, 1.59, 0.12), plant(0.62).at(2.68, 1.59, 0.13))
  n.add(plant(0.6, pot: 0xf3eadb).at(0.09, 1.21, 1.78))

  // Fridge above, freezer drawer below: one warm-white column
  let cream = mat(0xf4ecde, 0.28, coat: 0.7), inner = mat(0xf7f9fa, 0.5), fx = 2.86, fw2 = 0.76, wallT = 0.045
  let f = SCNNode()
  func shell(_ y: Double, _ h: Double) {
    f.add(box(fw2, wallT, 0.66, cream, r: 0.01).at(fw2 / 2, y, 0.33), box(fw2, wallT, 0.66, cream, r: 0.01).at(fw2 / 2, y + h - wallT, 0.33))
    for x in [wallT / 2, fw2 - wallT / 2] { f.add(box(wallT, h, 0.66, cream, r: 0.01).at(x, y, 0.33)) }
    f.add(box(fw2 - 0.02, h - 0.02, 0.03, inner, r: 0.002).at(fw2 / 2, y + 0.01, 0.03))
  }
  shell(0.06, 0.7); shell(0.77, 1.25); f.add(box(fw2 - 0.06, 0.06, 0.6, Look.dark(), r: 0.002).at(fw2 / 2, 0, 0.32))
  if doors.fridge > 0 {
    let lamp = Look.glow(0xffffff, 1.6); f.add(box(0.5, 0.012, 0.1, lamp, r: 0.003).at(fw2 / 2, 1.955, 0.34))
    let liner = mat(0xffffff, 0.45); liner.emission.contents = rgb(0xdfeef5); liner.emission.intensity = 0.32
    f.add(box(fw2 - 0.1, 1.14, 0.01, liner, r: 0.001).at(fw2 / 2, 0.82, 0.05))
    for y in [1.08, 1.36, 1.64] { f.add(box(fw2 - 0.1, 0.012, 0.5, Look.glass(0xe6f2f4, 0.5), r: 0.002).at(fw2 / 2, y, 0.34), box(fw2 - 0.1, 0.014, 0.012, Look.steel(), r: 0.002).at(fw2 / 2, y, 0.595)) }
    var q = Rand(s: 9)
    // Vegetable drawer, then food shelf by shelf.
    f.add(box(fw2 - 0.12, 0.2, 0.012, Look.glass(0xe6f2f4, 0.45), r: 0.004).at(fw2 / 2, 0.83, 0.59))
    for i in 0..<5 { f.add(ball(0.05, mat([0xc8372d, 0x5f9a3f, 0xe8862e, 0xc8372d, 0x7b3a78][i], 0.35, coat: 0.5)).at(0.13 + 0.125 * Double(i), 0.875, 0.45 + q.f(-0.05, 0.05))) }
    f.add(carton(0.24, 0x2f7fb8).at(0.14, 1.092, 0.42), carton(0.22, 0xf0a030).at(0.26, 1.092, 0.32), jar(0.05, 0.13, 0xb3372b).at(0.38, 1.092, 0.44), jar(0.045, 0.11, 0xe8c96a).at(0.49, 1.092, 0.4), bottle(0.24, 0x2f6b3a).at(0.62, 1.092, 0.42))
    f.add(box(0.2, 0.075, 0.13, mat(0xf4cf62, 0.55), r: 0.01).at(0.18, 1.372, 0.42), lathe([(0, 0), (0.07, 0), (0.1, 0.08), (0.1, 0.08), (0, 0.082)], mat(0x4f8f46, 0.7)).at(0.41, 1.372, 0.42))
    for i in 0..<6 { f.add(ball(0.026, mat(0xe9c7a2, 0.6)).at(0.55 + 0.055 * Double(i % 3), 1.4, 0.38 + 0.06 * Double(i / 3))); f.childNodes.last!.scale = V(1, 1.25, 1) }
    f.add(pot(0.09, 0.09, Look.sage(), 0xd9772a).at(0.2, 1.652, 0.4), carton(0.17, 0xc0563f).at(0.4, 1.652, 0.42), jar(0.05, 0.12, 0x7b2f4a).at(0.53, 1.652, 0.4), jar(0.045, 0.1, 0xe59a2a).at(0.64, 1.652, 0.42))
  }
  // Hinged on the left, so it opens away from the camera and shows the shelves.
  let fd = SCNNode().add(box(fw2 - 0.006, 1.24, 0.06, cream, r: 0.022).at(fw2 / 2, 0, 0.03), cyl(0.011, 0.42, Look.brass()).at(fw2 - 0.07, 0.34, 0.1), cyl(0.008, 0.045, Look.brass()).rot(.pi / 2, 0, 0).at(fw2 - 0.07, 0.38, 0.055), cyl(0.008, 0.045, Look.brass()).rot(.pi / 2, 0, 0).at(fw2 - 0.07, 0.72, 0.055))
  fd.add(box(fw2 - 0.1, 1.1, 0.012, inner, r: 0.01).at(fw2 / 2, 0.07, -0.004))
  if doors.fridge > 0 { for y in [0.2, 0.55, 0.88] { fd.add(box(fw2 - 0.16, 0.07, 0.09, Look.glass(0xe6f2f4, 0.6), r: 0.01).at(fw2 / 2, y, -0.05)) }; fd.add(bottle(0.27, 0xb8862a).at(0.24, 0.21, -0.05), bottle(0.25, 0x8a2a2a).at(0.36, 0.21, -0.05), carton(0.2, 0x5aa36a).at(0.52, 0.21, -0.05), jar(0.035, 0.1, 0xe8b94a).at(0.26, 0.56, -0.05), jar(0.035, 0.1, 0xa33a22).at(0.38, 0.56, -0.05)) }
  fd.rot(0, -doors.fridge * 1.95, 0).at(0, 0.775, 0.665); f.add(fd)
  let dr = SCNNode().add(box(fw2 - 0.006, 0.68, 0.06, cream, r: 0.022).at(fw2 / 2, 0, 0.03), cyl(0.011, 0.42, Look.brass()).rot(0, 0, .pi / 2).at(fw2 / 2 + 0.21, 0.58, 0.1), cyl(0.008, 0.045, Look.brass()).rot(.pi / 2, 0, 0).at(0.23, 0.58, 0.055), cyl(0.008, 0.045, Look.brass()).rot(.pi / 2, 0, 0).at(0.53, 0.58, 0.055))
  if doors.freezer > 0 {
    let bin = mat(0xe3eef4, 0.4)
    for x in [0.07, fw2 - 0.07] { dr.add(box(0.012, 0.4, 0.54, bin, r: 0.004).at(x, 0.08, -0.27)) }
    dr.add(box(fw2 - 0.14, 0.012, 0.54, bin, r: 0.002).at(fw2 / 2, 0.08, -0.27), box(fw2 - 0.14, 0.4, 0.012, bin, r: 0.004).at(fw2 / 2, 0.08, -0.535))
    let bags = [0x5f9a3f, 0x3f78b5, 0xd9772a, 0xb3372b, 0xf3eadb, 0x6b4a9a]
    for i in 0..<6 { dr.add(box(0.17, 0.34 + 0.03 * Double(i % 2), 0.1, mat(bags[i], 0.5, coat: 0.3), r: 0.03).rot(-0.1, 0.1 * Double(i % 3 - 1), 0).at(0.18 + 0.2 * Double(i % 3), 0.1, -0.13 - 0.22 * Double(i / 3))) }
  }
  dr.at(0, 0.07, 0.665 + doors.freezer * 0.44); f.add(dr)
  f.at(fx, 0, 0); n.add(f)
  // Little wooden top with a basket, up to the ceiling line
  n.add(basket(0.15, 0.15).at(3.16, 2.02, 0.34), plant(0.5, pot: 0xc8704a).at(3.5, 2.02, 0.35))

  // Pantry: tall cabinet on the left wall, two doors, shelves of jars
  let p = SCNNode(), pw = 1.02, ph = 2.04, pd = 0.56, wd = mat(0xc99a66, 0.6)
  p.add(box(pw, 0.03, pd, sage, r: 0.004).at(0, 0.08, pd / 2), box(pw, 0.05, pd + 0.03, sage, r: 0.008).at(0, 0.08 + ph, pd / 2), box(pw, 0.08, pd - 0.05, sageDark, r: 0.002).at(0, 0, pd / 2 - 0.02), box(pw, ph, 0.02, wd, r: 0.002).at(0, 0.08, 0.012))
  for s in [-1.0, 1] { p.add(box(0.025, ph, pd, sage, r: 0.004).at(s * (pw - 0.025) / 2, 0.08, pd / 2)) }
  if doors.pantry > 0 {
    let fills = [0xe8c98f, 0xc8522f, 0xf0e2c4, 0x7a4a2a, 0x9a3b2a, 0xe2b04a, 0x5f3a22, 0xd9b27a]
    for (k, y) in [0.11, 0.52, 0.9, 1.26, 1.6].enumerated() {
      if k > 0 { p.add(box(pw - 0.05, 0.022, pd - 0.06, wd, r: 0.003).at(0, y - 0.022, pd / 2 - 0.02)) }
      switch k {
      case 0:
        for s in [-1.0, 1] { p.add(box(0.36, 0.24, 0.32, mat(0xb98352, 0.9), r: 0.03).at(s * 0.23, y, 0.3)); for i in 0..<6 { p.add(ball(0.052, mat(s < 0 ? 0xc9a06a : 0xb8622c, 0.75)).at(s * 0.23 - 0.1 + 0.1 * Double(i % 3), y + 0.25, 0.24 + 0.11 * Double(i / 3))) } }
      case 3: for i in 0..<5 { p.add(cyl(0.05, 0.12, mat([0xb3372b, 0x2f7fb8, 0xe39a1f, 0x3c7560, 0xb3372b][i], 0.35, metal: 0.2)).at(-0.38 + 0.19 * Double(i), y, 0.36), cyl(0.0505, 0.05, mat(0xf6eeda, 0.6)).at(-0.38 + 0.19 * Double(i), y + 0.035, 0.36)) }
      default: for i in 0..<4 { p.add(jar(0.08, k == 4 ? 0.19 : 0.23, fills[(i + k * 3) % 8], level: 0.9 - 0.13 * Double((i + k) % 3)).at(-0.35 + 0.235 * Double(i), y, 0.34)) }
      }
    }
    let lamp = Look.glow(0xffe2b0, 1.2); p.add(box(pw - 0.1, 0.012, 0.03, lamp, r: 0.003).at(0, 2.095, pd - 0.06))
  }
  for s in [-1.0, 1] {
    let d = SCNNode(); d.add(front(pw / 2 - 0.006, ph - 0.005, sage, handle: s < 0 ? "right" : "left").at(-s * pw / 4, 0, 0.008))
    d.rot(0, s * doors.pantry * 1.85, 0).at(s * pw / 2, 0.085, pd); p.add(d)
  }
  p.rot(0, .pi / 2, 0).at(0, 0, 2.59); n.add(p)
  n.add(basket(0.17, 0.2).at(0.3, 2.17, 2.36), basket(0.13, 0.14).at(0.3, 2.17, 2.76))

  // Island
  let ix = 2.36, iz = 2.24
  n.add(box(1.5, 0.8, 0.56, mat(0xf8f1e4, 0.55), r: 0.006).at(ix, 0.1, iz), box(1.42, 0.1, 0.48, sageDark, r: 0.002).at(ix, 0, iz), box(1.68, 0.045, 0.72, mat(0xc18d58, 0.42), r: 0.012).at(ix, 0.9, iz))
  for i in 0..<3 { n.add(front(0.488, 0.78, mat(0xf8f1e4, 0.55), handle: "").at(ix - 0.5 + 0.5 * Double(i), 0.11, iz + 0.286)) }
  for x in [1.95, 2.75] {
    n.add(cyl(0.17, 0.05, mat(0xc18d58, 0.5)).at(x, 0.62, iz + 0.62), torus(0.13, 0.008, Look.brass()).at(x, 0.24, iz + 0.62))
    for a in 0..<4 { let q = Double(a) * .pi / 2 + .pi / 4; n.add(cyl(0.013, 0.62, Look.dark()).rot(0.12 * sin(q), 0, -0.12 * cos(q)).at(x + 0.17 * cos(q), 0, iz + 0.62 + 0.17 * sin(q))) }
  }
  // Rug
  let rug = SCNNode(geometry: SCNPlane(width: 1.5, height: 0.62)); rug.geometry!.materials = [texture(image(600, 248) { c in
    c.setFillColor(rgb(0xb8573a).cgColor); c.fill(CGRect(x: 0, y: 0, width: 600, height: 248)); c.setStrokeColor(rgb(0xf3e2c2).cgColor); c.setLineWidth(6); c.stroke(CGRect(x: 14, y: 14, width: 572, height: 220))
    c.setFillColor(rgb(0xf0a030).cgColor); for i in 0..<9 { let x = 60.0 + Double(i) * 60; c.move(to: CGPoint(x: x, y: 84)); c.addLine(to: CGPoint(x: x + 26, y: 124)); c.addLine(to: CGPoint(x: x, y: 164)); c.addLine(to: CGPoint(x: x - 26, y: 124)); c.fillPath() }
  }, 0.95)]; rug.rot(-.pi / 2, 0, 0).at(1.62, 0.006, 1.2); n.add(rug)
  return n
}
