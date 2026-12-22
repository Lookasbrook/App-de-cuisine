// The ten appliances of seed/appareils.json, modelled in metres, standing on y = 0 and facing +z.
import SceneKit

enum Look {
  static let cream = { mat(0xf3eadb, 0.32, coat: 0.6) }
  static let sage = { mat(0x2b6650, 0.36, coat: 0.5) }
  static let steel = { mat(0xc9c7c3, 0.27, metal: 1) }
  static let dark = { mat(0x23211f, 0.38, coat: 0.3) }
  static let brass = { mat(0xc79a4b, 0.28, metal: 1) }
  static let glassDark = { mat(0x14171a, 0.07, coat: 1) }
  static let rubber = { mat(0x2b2927, 0.8) }
  static let mango = { mat(0xf0a030, 0.4, coat: 0.4) }
  static let wood = { mat(0xb98352, 0.55) }
  static func glass(_ hex: Int = 0xdfeaea, _ alpha: CGFloat = 0.28) -> SCNMaterial {
    let m = mat(0x7d9190, 0.05); m.transparencyMode = .aOne; m.transparent.contents = NSColor(white: 1, alpha: alpha * 0.7); m.blendMode = .alpha; m.writesToDepthBuffer = false; m.isDoubleSided = true; return m
  }
  static func glow(_ hex: Int, _ k: CGFloat = 1) -> SCNMaterial { let m = mat(hex, 0.6); m.emission.contents = rgb(hex); m.emission.intensity = k; return m }
}

func knob(_ r: Double, _ m: SCNMaterial, mark: Bool = true) -> SCNNode {
  let n = SCNNode()
  n.add(cyl(r, r * 0.9, m).rot(.pi / 2, 0, 0), cyl(r * 1.18, 0.004, Look.dark()).rot(.pi / 2, 0, 0))
  if mark { n.add(box(r * 0.16, r * 0.8, 0.003, Look.cream(), r: 0.001).at(0, 0, r * 0.9)) }
  return n
}
func feet(_ w: Double, _ d: Double) -> SCNNode {
  let n = SCNNode()
  for x in [-1.0, 1] { for z in [-1.0, 1] { n.add(cyl(0.012, 0.012, Look.rubber()).at(x * (w / 2 - 0.03), 0, z * (d / 2 - 0.03))) } }
  return n
}
func digits(_ text: String, _ size: Double, _ hex: Int) -> SCNNode {
  let t = SCNText(string: text, extrusionDepth: 0.2); t.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold); t.flatness = 0.1
  t.materials = [Look.glow(hex)]
  let n = SCNNode(geometry: t); let b = t.boundingBox
  n.pivot = SCNMatrix4MakeTranslation((b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2, 0)
  let k = CGFloat(size) / 10; n.scale = SCNVector3(k, k, k)
  return n
}

func appliance(_ id: String) -> SCNNode {
  let n = SCNNode()
  switch id {
  case "micro_ondes":
    n.add(feet(0.48, 0.34), box(0.48, 0.28, 0.35, Look.cream(), r: 0.03).at(0, 0.012, 0))
    n.add(box(0.335, 0.225, 0.02, Look.dark(), r: 0.018).at(-0.055, 0.04, 0.172))
    n.add(box(0.275, 0.165, 0.008, Look.glassDark(), r: 0.012).at(-0.058, 0.07, 0.183))
    n.add(cyl(0.007, 0.19, Look.brass()).at(0.092, 0.057, 0.212), cyl(0.005, 0.03, Look.brass()).rot(.pi / 2, 0, 0).at(0.092, 0.075, 0.185), cyl(0.005, 0.03, Look.brass()).rot(.pi / 2, 0, 0).at(0.092, 0.228, 0.185))
    n.add(box(0.085, 0.036, 0.006, Look.glassDark(), r: 0.005).at(0.175, 0.215, 0.174), digits("12:30", 0.02, 0xffc46b).at(0.175, 0.233, 0.178))
    n.add(knob(0.027, Look.brass()).at(0.175, 0.165, 0.175), knob(0.027, Look.brass()).at(0.175, 0.088, 0.175))
  case "air_fryer":
    n.add(feet(0.22, 0.24), box(0.27, 0.315, 0.29, Look.sage(), r: 0.07).at(0, 0.01, 0))
    // Control panel on the top slope, basket drawer below with its window and handle.
    n.add(box(0.19, 0.062, 0.012, Look.glassDark(), r: 0.02).at(0, 0.222, 0.142), digits("200°", 0.034, 0xffc46b).at(-0.035, 0.253, 0.1495), knob(0.016, Look.brass()).at(0.062, 0.253, 0.148))
    n.add(box(0.236, 0.17, 0.034, Look.sage(), r: 0.028).at(0, 0.035, 0.14), box(0.242, 0.176, 0.02, Look.dark(), r: 0.028).at(0, 0.032, 0.138))
    let win = mat(0x5a2a0e, 0.12, coat: 1); win.emission.contents = rgb(0xff8a2a); win.emission.intensity = 0.35
    n.add(box(0.15, 0.062, 0.008, win, r: 0.018).at(0, 0.128, 0.156))
    n.add(box(0.05, 0.036, 0.085, Look.dark(), r: 0.015).at(0, 0.066, 0.195), box(0.054, 0.012, 0.075, Look.brass(), r: 0.005).at(0, 0.098, 0.2))
  case "mijoteuse":
    n.add(lathe([(0, 0.012), (0.13, 0.012), (0.13, 0.012), (0.158, 0.03), (0.168, 0.1), (0.17, 0.165), (0.17, 0.165), (0.0, 0.165)], Look.cream(), sx: 1.14, sz: 0.9), feet(0.26, 0.2))
    n.add(lathe([(0.15, 0.162), (0.172, 0.166), (0.176, 0.176), (0.16, 0.184), (0.15, 0.182)], Look.dark(), sx: 1.14, sz: 0.9))
    n.add(lathe([(0.0, 0.176), (0.15, 0.172)], mat(0x9c3b1a, 0.45), sx: 1.14, sz: 0.9))
    n.add(lathe([(0.158, 0.184), (0.13, 0.212), (0.07, 0.232), (0.0, 0.238)], Look.glass(0xe8f2f2, 0.34), sx: 1.14, sz: 0.9))
    let rim = torus(0.158, 0.005, Look.steel()).at(0, 0.186, 0); rim.scale = V(1.14, 1, 0.9); n.add(rim)
    n.add(cyl(0.009, 0.016, Look.brass()).at(0, 0.236, 0), lathe([(0, 0.25), (0.026, 0.25), (0.03, 0.262), (0.02, 0.272), (0, 0.274)], Look.dark()))
    for s in [-1.0, 1] { n.add(box(0.045, 0.02, 0.085, Look.dark(), r: 0.01).at(s * 0.203, 0.125, 0)) }
    n.add(knob(0.026, Look.brass()).at(0, 0.075, 0.149))
  case "autocuiseur":
    n.add(lathe([(0, 0.0), (0.13, 0.0), (0.13, 0.0), (0.142, 0.012), (0.145, 0.06), (0.145, 0.19), (0.145, 0.19), (0, 0.19)], Look.steel()))
    n.add(lathe([(0.1455, 0.0), (0.15, 0.008), (0.15, 0.05), (0.1455, 0.056)], Look.dark()))
    n.add(lathe([(0.152, 0.19), (0.157, 0.2), (0.152, 0.212), (0.125, 0.24), (0.07, 0.258), (0, 0.262)], Look.dark()), torus(0.153, 0.005, Look.steel()).at(0, 0.192, 0))
    n.add(box(0.05, 0.028, 0.15, Look.dark(), r: 0.014).at(0, 0.262, 0), box(0.026, 0.007, 0.1, Look.brass(), r: 0.003).at(0, 0.289, 0))
    n.add(cyl(0.011, 0.03, Look.steel()).at(0.07, 0.25, -0.03), ball(0.013, mat(0xb3372b, 0.4)).at(0.07, 0.285, -0.03))
    for s in [-1.0, 1] { n.add(box(0.05, 0.022, 0.08, Look.dark(), r: 0.01).at(s * 0.166, 0.145, 0)) }
    n.add(box(0.13, 0.105, 0.02, Look.glassDark(), r: 0.012).at(0, 0.045, 0.14), digits("0:35", 0.034, 0xffc46b).at(0, 0.115, 0.152))
    for x in [-0.035, 0.0, 0.035] { n.add(cyl(0.008, 0.004, Look.brass()).rot(.pi / 2, 0, 0).at(x, 0.068, 0.15)) }
  case "riz_cuiseur":
    n.add(lathe([(0, 0.0), (0.105, 0.0), (0.105, 0.0), (0.128, 0.018), (0.14, 0.08), (0.138, 0.15), (0.13, 0.17), (0.13, 0.17), (0, 0.17)], mat(0xffffff, 0.3, coat: 0.7), sx: 1.0, sz: 1.08))
    n.add(lathe([(0.132, 0.172), (0.135, 0.18), (0.126, 0.21), (0.08, 0.24), (0, 0.248)], mat(0xffffff, 0.3, coat: 0.7), sx: 1.0, sz: 1.08))
    let seam = torus(0.133, 0.004, Look.brass()).at(0, 0.172, 0); seam.scale = V(1, 1, 1.08); n.add(seam)
    n.add(cyl(0.016, 0.008, Look.steel()).at(0, 0.243, -0.05))
    n.add(box(0.075, 0.018, 0.034, Look.sage(), r: 0.009).at(0, 0.19, 0.135))
    n.add(box(0.085, 0.07, 0.016, Look.cream(), r: 0.014).at(0, 0.05, 0.142), box(0.03, 0.03, 0.012, Look.sage(), r: 0.008).at(0, 0.058, 0.152), cyl(0.005, 0.003, Look.glow(0xff9d3c)).rot(.pi / 2, 0, 0).at(0, 0.104, 0.151))
    // The bail handle, folded back.
    let bail = torus(0.146, 0.006, Look.steel()).rot(0.42, 0, 0).at(0, 0.165, 0); n.add(bail)
  case "mixeur":
    n.add(lathe([(0, 0), (0.088, 0), (0.088, 0), (0.092, 0.01), (0.082, 0.08), (0.066, 0.13), (0.066, 0.13), (0, 0.13)], Look.sage()))
    n.add(knob(0.024, Look.brass()).rot(-0.14, 0, 0).at(0, 0.058, 0.084), torus(0.067, 0.004, Look.brass()).at(0, 0.131, 0))
    n.add(lathe([(0, 0.14), (0.05, 0.142), (0.058, 0.2), (0.068, 0.29), (0.068, 0.29), (0, 0.292)], mat(0xf08a3c, 0.35)))
    n.add(lathe([(0.05, 0.135), (0.062, 0.2), (0.078, 0.36), (0.079, 0.372)], Look.glass(0xe4f0f0, 0.3)))
    n.add(lathe([(0, 0.4), (0.03, 0.4), (0.03, 0.4), (0.032, 0.384), (0.076, 0.382), (0.083, 0.374), (0.081, 0.36)], Look.dark()))
    n.add(lathe([(0.052, 0.13), (0.055, 0.14), (0.052, 0.152)], Look.steel()))
    let h = torus(0.062, 0.0085, Look.glass(0xe4f0f0, 0.6)).rot(.pi / 2, 0, 0).at(0.092, 0.262, 0); h.scale = V(0.62, 1, 1.15); n.add(h)
  case "robot":
    n.add(box(0.21, 0.125, 0.22, Look.cream(), r: 0.035), feet(0.2, 0.2))
    n.add(knob(0.026, Look.brass()).at(0.045, 0.062, 0.112), box(0.05, 0.022, 0.008, Look.dark(), r: 0.006).at(-0.045, 0.052, 0.109))
    n.add(cyl(0.05, 0.02, Look.dark()).at(0, 0.122, 0))
    n.add(lathe([(0, 0.145), (0.085, 0.145), (0.092, 0.17), (0.094, 0.2), (0.094, 0.2), (0, 0.205)], mat(0x5d9a4a, 0.6)))
    n.add(lathe([(0.08, 0.138), (0.098, 0.15), (0.1, 0.27)], Look.glass(0xe4f0f0, 0.3)), lathe([(0.102, 0.268), (0.104, 0.276), (0.09, 0.285), (0, 0.287)], Look.glass(0xe8f2f2, 0.45)), torus(0.102, 0.004, Look.dark()).at(0, 0.27, 0))
    n.add(cyl(0.012, 0.12, Look.steel()).at(0, 0.145, 0))
    n.add(box(0.075, 0.075, 0.055, Look.glass(0xe4f0f0, 0.5), r: 0.016).at(0.03, 0.285, 0), box(0.06, 0.05, 0.042, Look.sage(), r: 0.012).at(0.03, 0.325, 0))
    let h = torus(0.055, 0.009, Look.dark()).rot(.pi / 2, 0, 0).at(-0.112, 0.21, 0); h.scale = V(0.6, 1, 1); n.add(h)
  case "grille_pain":
    n.add(feet(0.3, 0.18), box(0.31, 0.19, 0.185, Look.sage(), r: 0.05).at(0, 0.01, 0))
    n.add(box(0.316, 0.022, 0.19, Look.brass(), r: 0.01).at(0, 0.018, 0))
    for z in [-0.036, 0.036] {
      n.add(box(0.2, 0.008, 0.034, Look.dark(), r: 0.003).at(0, 0.196, z))
      n.add(box(0.125, 0.115, 0.017, mat(0xd99a52, 0.85), r: 0.008).at(0, 0.115, z), box(0.108, 0.1, 0.0185, mat(0xf0c98a, 0.9), r: 0.006).at(0, 0.122, z))
      n.add(ball(0.0635, mat(0xd99a52, 0.85)).at(0, 0.222, z)); n.childNodes.last!.scale = V(1, 0.34, 0.134)
      n.add(ball(0.055, mat(0xf0c98a, 0.9)).at(0, 0.22, z)); n.childNodes.last!.scale = V(1, 0.33, 0.169)
    }
    n.add(box(0.008, 0.1, 0.014, Look.dark(), r: 0.003).at(0.155, 0.055, 0), box(0.034, 0.016, 0.044, Look.brass(), r: 0.007).at(0.17, 0.14, 0), knob(0.017, Look.brass()).rot(0, .pi / 2, 0).at(0.155, 0.075, 0.05))
  case "four":
    n.add(box(0.6, 0.6, 0.5, Look.sage(), r: 0.014), box(0.59, 0.095, 0.012, Look.sage(), r: 0.006).at(0, 0.495, 0.25))
    for x in [-0.23, -0.15, 0.15, 0.23] { n.add(knob(0.024, Look.brass()).at(x, 0.543, 0.258)) }
    n.add(box(0.16, 0.05, 0.006, Look.glassDark(), r: 0.006).at(0, 0.518, 0.256), digits("180°", 0.028, 0xffc46b).at(0, 0.543, 0.261))
    n.add(box(0.565, 0.43, 0.03, Look.sage(), r: 0.012).at(0, 0.035, 0.255), box(0.43, 0.25, 0.012, Look.dark(), r: 0.02).at(0, 0.075, 0.268))
    let win = Look.glow(0xff9a3a, 0.55); win.diffuse.contents = rgb(0x7a3510)
    n.add(box(0.39, 0.21, 0.004, win, r: 0.012).at(0, 0.095, 0.275), box(0.36, 0.005, 0.004, Look.steel(), r: 0.001).at(0, 0.165, 0.279))
    n.add(lathe([(0, 0.175), (0.08, 0.175), (0.085, 0.215), (0.06, 0.245), (0, 0.255)], mat(0xc9762c, 0.6), sx: 1, sz: 0.02).at(0, 0, 0.281))
    n.add(cyl(0.011, 0.46, Look.brass()).rot(0, 0, .pi / 2).at(0.23, 0.405, 0.32))
    for x in [-0.2, 0.2] { n.add(cyl(0.008, 0.05, Look.brass()).rot(.pi / 2, 0, 0).at(x, 0.405, 0.272)) }
  case "plaque":
    n.add(box(0.6, 0.035, 0.5, Look.steel(), r: 0.012), box(0.58, 0.012, 0.48, Look.glassDark(), r: 0.006).at(0, 0.03, 0))
    for (x, z, r) in [(-0.15, -0.1, 0.075), (0.15, -0.1, 0.095), (-0.15, 0.11, 0.095), (0.15, 0.11, 0.075)] {
      let hot = x < 0 && z > 0
      n.add(torus(r, 0.0022, hot ? Look.glow(0xff5a1f, 1.2) : mat(0x8a8d90, 0.5)).at(x, 0.0425, z), torus(r * 0.62, 0.0016, hot ? Look.glow(0xff5a1f, 1) : mat(0x6a6d70, 0.5)).at(x, 0.0425, z))
      if hot { n.add(cyl(r * 0.95, 0.0008, Look.glow(0xc93a10, 0.7)).at(x, 0.0415, z)) }
    }
    n.add(pot(0.085, 0.085, Look.steel(), 0xc0531f).at(0.15, 0.043, -0.1))
    for x in [-0.06, -0.02, 0.02, 0.06] { n.add(cyl(0.006, 0.001, mat(0xd8d8d8, 0.5)).at(x, 0.042, 0.215)) }
  default: break
  }
  return n
}

/// A round pan with two handles and something good in it.
func pot(_ r: Double, _ h: Double, _ m: SCNMaterial, _ food: Int) -> SCNNode {
  let n = SCNNode()
  n.add(lathe([(0, 0), (r * 0.94, 0), (r * 0.94, 0), (r, 0.008), (r, h), (r * 1.05, h + 0.004), (r * 0.97, h + 0.005), (r * 0.96, h * 0.5)], m))
  n.add(cyl(r * 0.965, 0.002, mat(food, 0.35, coat: 0.4)).at(0, h * 0.78, 0))
  for s in [-1.0, 1] { let t = torus(r * 0.26, 0.006, m).at(s * r * 1.12, h * 0.78, 0); t.scale = V(1, 1, 1.2); n.add(t) }
  return n
}
