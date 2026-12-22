// studio icons <outDir> [id...]   |  studio room <outDir> [preview]
import AppKit
import SceneKit

setbuf(stdout, nil)
let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "icons", out = args.count > 2 ? args[2] : "."

/// The appliance on nothing: colour + alpha, with its soft contact shadow kept as black alpha.
func icon(_ id: String, _ size: Int, _ passes: Int) {
  let model = appliance(id)
  let (lo, hi) = bounds(model)
  let c = (lo + hi) / 2, span = simd_length(hi - lo)
  func shot(_ withModel: Bool, _ white: Bool) -> [Float] {
    let s = Studio(extent: span * 1.1)
    s.keyDirection = simd_double3(-0.7, 1.15, 0.75)
    if withModel { s.scene.rootNode.addChildNode(model) }
    if white {
      let f = box(12, 0.02, 12, mat(0xe8e4de, 0.95), r: 0).at(0, -0.02, 0); s.scene.rootNode.addChildNode(f)
    }
    let yaw = 0.52, pitch = 0.36, dist = span * 4.4
    let eye = c + simd_double3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
    let r = s.render(Shot(eye: eye, target: c, fov: 13.6, width: size, height: size), passes: passes, center: c)
    model.removeFromParentNode()
    return r
  }
  let with = shot(true, true), floor = shot(false, true), alone = shot(true, false)
  var px = [UInt8](repeating: 0, count: size * size * 4)
  for i in 0..<(size * size) {
    let k = i * 4, a = min(1, max(0, alone[k + 3]))
    let lw = with[k] + with[k + 1] + with[k + 2], lf = floor[k] + floor[k + 1] + floor[k + 2]
    let shadow = (1 - a) * min(1, max(0, 1 - lw / max(lf, 0.001))) * 0.75
    let alpha = a + shadow
    for ch in 0..<3 {
      // Un-mix the floor out of edge pixels, then darken by the shadow share.
      let own = a > 0.01 ? max(0, (with[k + ch] - (1 - a) * floor[k + ch] * (1 - shadow))) / a : 0
      px[k + ch] = UInt8(min(255, max(0, tone(own, 0.40) * a / max(alpha, 0.001) * 255)))
    }
    px[k + 3] = UInt8(min(255, alpha * 255))
  }
  save(px, size, size, "\(out)/\(id).png")
  print(id)
}
func bounds(_ n: SCNNode) -> (simd_double3, simd_double3) {
  var lo = simd_double3(repeating: 1e9), hi = -lo
  n.enumerateHierarchy { m, _ in
    guard let g = m.geometry, !(g is SCNText) else { return }
    let b = g.boundingBox
    for x in [b.min.x, b.max.x] { for y in [b.min.y, b.max.y] { for z in [b.min.z, b.max.z] {
      let p = n.convertPosition(SCNVector3(x, y, z), from: m), q = simd_double3(p); lo = min(lo, q); hi = max(hi, q)
    } } }
  }
  return (lo, hi)
}

let catalogue = ["four", "plaque", "micro_ondes", "air_fryer", "mijoteuse", "autocuiseur", "riz_cuiseur", "mixeur", "robot", "grille_pain"]
if mode == "icons" {
  let preview = args.contains("preview"), ids = args.dropFirst(3).filter { catalogue.contains($0) }
  for id in ids.isEmpty ? catalogue : ids { icon(id, preview ? 320 : 512, preview ? 24 : 160) }
}

// ---------------------------------------------------------------------------
// The room: `frames` angles with everything closed, then each opening seen from its best angle.


let yaws: (Double, Double) = (0.20, 1.02), frames = 21
let aspect = (w: 1080, h: 1000)
let centre = simd_double3(1.9, 0.86, 1.72)
func roomShot(_ yaw: Double, _ scale: Double) -> Shot {
  let pitch = 0.47, d = 15.5
  return Shot(eye: centre + simd_double3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * d, target: centre, fov: 19.4, width: Int(Double(aspect.w) * scale), height: Int(Double(aspect.h) * scale))
}
func yawOf(_ i: Int) -> Double { yaws.0 + (yaws.1 - yaws.0) * Double(i) / Double(frames - 1) }
/// Frame from which each door is opened: the resting one, so that the room never turns by itself.
let focus = ["frigo": 10, "congelateur": 10, "garde_manger": 10, "epices": 10]
let exposure: Float = 0.40
let ground: [Float] = [247, 248, 246]

func studioRoom(_ d: Doors, _ extra: SCNNode? = nil) -> Studio {
  let s = Studio(extent: 3.4)
  s.keyDirection = simd_double3(0.55, 1.25, 1.0); s.keySpread = 0.2
  s.scene.rootNode.addChildNode(room(d)); if let extra { s.scene.rootNode.addChildNode(extra) }
  return s
}
/// On the app's own ground colour, so the room floats on the page without a frame.
func pixels(_ s: Studio, _ shot: Shot, _ passes: Int) -> [UInt8] {
  let l = s.render(shot, passes: passes, center: centre), n = shot.width * shot.height
  var px = [UInt8](repeating: 255, count: n * 4)
  for i in 0..<n { let k = i * 4, a = min(1, l[k + 3]); for c in 0..<3 { px[k + c] = UInt8(min(255, tone(l[k + c] / max(a, 0.001), exposure) * 255 * a + ground[c] * (1 - a) + 0.5)) } }
  return px
}
if mode == "room" {
  let preview = args.contains("preview")
  if preview {
    let list: [(String, Int, Doors)] = [("a", 0, Doors()), ("b", 10, Doors()), ("c", 20, Doors()), ("d", 10, Doors(fridge: 1)), ("e", 10, Doors(freezer: 1)), ("f", 10, Doors(pantry: 1))]
    for (name, i, d) in list {
      let extra = SCNNode()
      if name == "b" || name == "c" { for s in slots { extra.add(appliance(s.id).rot(0, s.turn, 0).at(s.x, s.y, s.z)) } }
      let shot = roomShot(yawOf(i), 0.7); save(pixels(studioRoom(d, extra), shot, 40), shot.width, shot.height, "\(out)/\(name).png")
    }
  }
  if !preview {
    // room <out> frames | doors | things <id>...
    let what = args[3], passes = 96
    if what == "pack" { packAll(out) }
    if what == "frames" {
      let s = studioRoom(Doors())
      for i in 0..<frames { let shot = roomShot(yawOf(i), 1); save(pixels(s, shot, passes), shot.width, shot.height, "\(out)/f\(i).png") }
    } else if what == "doors" {
      for (zone, i) in focus.sorted(by: { $0.key < $1.key }) where zone != "epices" {
        for k in 1...6 {
          let e = Double(k) / 6, v = e < 0.5 ? 2 * e * e : 1 - 2 * (1 - e) * (1 - e)
          var d = Doors(); if zone == "frigo" { d.fridge = v } else if zone == "congelateur" { d.freezer = v } else { d.pantry = v }
          let shot = roomShot(yawOf(i), 1); save(pixels(studioRoom(d), shot, passes), shot.width, shot.height, "\(out)/d_\(zone)_\(k).png")
        }
      }
    } else if what == "things" {
      for s in slots where args.contains(s.id) {
        let st = studioRoom(Doors(), appliance(s.id).rot(0, s.turn, 0).at(s.x, s.y, s.z))
        for i in 0..<frames { let shot = roomShot(yawOf(i), 1); save(pixels(st, shot, passes), shot.width, shot.height, "\(out)/t_\(s.id)_\(i).png") }
      }
    } else if what == "map" {
      // Where each piece of furniture is on every frame, 0...1.
      func hull(_ lo: simd_double3, _ hi: simd_double3, _ s: Shot) -> [(Double, Double)] {
        var p: [(Double, Double)] = []
        for x in [lo.x, hi.x] { for y in [lo.y, hi.y] { for z in [lo.z, hi.z] { p.append(s.project(simd_double3(x, y, z))) } } }
        p.sort { $0.0 == $1.0 ? $0.1 < $1.1 : $0.0 < $1.0 }
        func half(_ q: [(Double, Double)]) -> [(Double, Double)] {
          var h: [(Double, Double)] = []
          for c in q { while h.count > 1, (h[h.count - 1].0 - h[h.count - 2].0) * (c.1 - h[h.count - 2].1) - (h[h.count - 1].1 - h[h.count - 2].1) * (c.0 - h[h.count - 2].0) <= 0 { h.removeLast() }; h.append(c) }
          h.removeLast(); return h
        }
        return half(p) + half(p.reversed())
      }
      print("// Generated by tool/studio3d (./build.sh room). Do not edit.\n\n/// Outline of each openable zone on every frame, as x, y pairs from 0 to 1.\nconst kitchenOutlines = <String, List<List<double>>>{")
      for z in zoneBoxes {
        print("  '\(z.id)': [")
        for i in 0..<frames { print("    [" + hull(z.lo, z.hi, roomShot(yawOf(i), 1)).flatMap { [$0.0, $0.1] }.map { String(format: "%.4f", $0) }.joined(separator: ", ") + "],") }
        print("  ],")
      }
      print("};\n\n/// Frame from which each zone is opened.\nconst kitchenFocus = <String, int>{")
      for (k, v) in focus.sorted(by: { $0.key < $1.key }) { print("  '\(k)': \(v),") }
      print("};\n\nconst kitchenFrames = \(frames);\nconst kitchenAspect = \(aspect.w) / \(aspect.h);")
    }
  }
}
