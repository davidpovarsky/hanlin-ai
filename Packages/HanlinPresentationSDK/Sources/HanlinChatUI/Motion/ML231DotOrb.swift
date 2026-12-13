#if canImport(SwiftUI)
import SwiftUI

// Tommy Purcell Motion Lab, ThinkingDotOrb, revision 66f36378724c093793b7534e2c01aea272f5dc22.
// Adapted only for symbol names, host ink and lifecycle; original engine below.
/*
MIT License

Copyright (c) 2026 Tommy Purcell

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

*/
// MARK: - math helpers
func ml231Lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
func ml231Clamp(_ x: Double, _ a: Double = 0, _ b: Double = 1) -> Double { min(max(x, a), b) }
func ml231Smooth(_ x: Double) -> Double { let t = ml231Clamp(x); return t * t * t * (t * (t * 6 - 15) + 10) }
/// progress 0...1 of t between a and b, eased
func ml231Segment(_ t: Double, _ a: Double, _ b: Double) -> Double { ml231Smooth((t - a) / (b - a)) }
/// underdamped ml231Spring step response, 0 before the event, settles at 1
func ml231Spring(_ tau: Double, freq: Double = 2.0, zeta: Double = 0.62) -> Double {
  if tau <= 0 { return 0 }
  let w = 2 * Double.pi * freq, wd = w * (1 - zeta * zeta).squareRoot()
  return 1 - exp(-zeta * w * tau) * (cos(wd * tau) + zeta * w / wd * sin(wd * tau))
}

// MARK: - dot orb engine
struct ML231Point { var x = 0.0, y = 0.0, z = 0.0, s = 1.0, a = 1.0 }
struct ML231OrbFrame { var pts: [ML231Point]; var yaw = 0.0; var pitch = 0.0; var links = 0.0 }

func ml231Hash(_ i: Int, _ salt: Int = 0) -> Double {
  let v = sin(Double(i) * 12.9898 + Double(salt) * 78.233) * 43758.5453
  return v - floor(v)
}
func ml231Clamp01(_ v: Double) -> Double { min(max(v, 0), 1) }

// Points spread evenly over a sphere (the Fibonacci sphere).
func ml231Fibonacci(_ n: Int, _ i: Int) -> (x: Double, y: Double, z: Double) {
  let y = 1 - 2 * (Double(i) + 0.5) / Double(n)
  let r = sqrt(max(0, 1 - y * y))
  let th = Double(i) * 2.399963229728653
  return (r * cos(th), y, r * sin(th))
}

let ML231Tau = 2 * Double.pi

// ph is the loop phase 0...1; a(k) is an angle that turns k whole times per loop.
func ml231OrbFrame(_ kind: Int, _ ph: Double, _ n: Int) -> ML231OrbFrame {
  func a(_ k: Double) -> Double { ML231Tau * k * ph }
  var f = ML231OrbFrame(pts: [])
  f.pts.reserveCapacity(n + 40)
  switch kind {
  case 0: // Scanning
    let scan = a(3)
    for i in 0..<n {
      let p = ml231Fibonacci(n, i)
      var d = atan2(p.z, p.x) - scan
      d = atan2(sin(d), cos(d))
      let w = exp(-d * d / (2 * 0.13 * 0.13))
      f.pts.append(ML231Point(x: p.x, y: p.y, z: p.z, s: 1 + 0.7 * w, a: 0.6 + 0.4 * w))
    }
    for j in 0..<26 {
      let lat = (Double(j) / 25 - 0.5) * Double.pi * 0.96
      f.pts.append(ML231Point(x: cos(lat) * cos(scan), y: sin(lat), z: cos(lat) * sin(scan), s: 1.35, a: 1))
    }
    f.yaw = a(1) + 0.4; f.pitch = 0.38
  case 1: // Braiding
    let m = max(18, n / 7)
    for i in 0..<n / 4 {
      let p = ml231Fibonacci(n / 4, i)
      f.pts.append(ML231Point(x: p.x, y: p.y, z: p.z, s: 0.65, a: 0.28))
    }
    for k in 0..<3 {
      for j in 0..<m {
        let s = Double(j) / Double(m - 1) * 2 - 1
        let ang = s * Double.pi * 2.5 + a(2) + Double(k) * ML231Tau / 3
        let r = sqrt(max(0, 1 - s * s)) * (1.0 + 0.05 * sin(a(3) + s * 6))
        f.pts.append(ML231Point(x: r * cos(ang), y: s, z: r * sin(ang), s: 1.45, a: 0.45 + 0.55 * sqrt(max(0, 1 - s * s))))
      }
    }
    f.yaw = a(1); f.pitch = 0.42
  case 2: // Drafting
    let cols = max(14, n / 5)
    for i in 0..<cols {
      let th = ML231Tau * Double(i) / Double(cols)
      let center = 0.3 * sin(2 * th + a(2))
      let len = 0.55 + 0.45 * sin(3 * th - a(3))
      for b in 0..<5 {
        let y = center + Double(b - 2) * 0.13 * len
        let r = sqrt(max(0, 1 - y * y))
        f.pts.append(ML231Point(x: r * cos(th), y: y, z: r * sin(th), s: 0.9 + 0.5 * len, a: 0.5 + 0.5 * (1 - abs(Double(b - 2)) / 3)))
      }
    }
    f.yaw = a(1) + 0.5; f.pitch = 0.5
  case 3: // Breathing
    for ringIndex in 0..<2 {
      let cnt = ringIndex == 0 ? n * 2 / 3 : n / 3
      let scale = ringIndex == 0 ? 1.0 : 0.66
      for i in 0..<cnt {
        let th = ML231Tau * Double(i) / Double(cnt)
        let wob = 1 + 0.11 * sin(3 * th + a(2) + Double(ringIndex)) + 0.05 * sin(5 * th - a(3))
        let r = 0.9 * scale * wob * (1 + 0.08 * sin(a(3)))
        f.pts.append(ML231Point(x: r * cos(th), y: r * sin(th), z: 0.12 * sin(2 * th + a(1)) * scale, s: ringIndex == 0 ? 1.15 : 0.85, a: ringIndex == 0 ? 1 : 0.7))
      }
    }
    f.yaw = 0.5 * sin(a(1)); f.pitch = 0.75 + 0.15 * sin(a(1) + 1)
  case 4: // Shaping
    let c = ph * 3
    let ml231Segment = Int(floor(c)), fr = c - floor(c)
    let e = ml231Smooth((fr - 0.18) / 0.64)
    func shapeR(_ idx: Int, _ th: Double) -> Double {
      if idx == 0 { return 1 }
      let sides = idx == 1 ? 3.0 : 4.0
      let step = ML231Tau / sides
      var m = th.truncatingRemainder(dividingBy: step); if m < 0 { m += step }
      return cos(Double.pi / sides) / cos(m - step / 2)
    }
    let from = ml231Segment % 3, to = (ml231Segment + 1) % 3
    let layers = 3
    let cnt = n / layers
    for l in 0..<layers {
      let z = Double(l - 1) * 0.34
      for i in 0..<cnt {
        let th = ML231Tau * Double(i) / Double(cnt) + Double(l) * 0.1
        let r = ml231Lerp(shapeR(from, th), shapeR(to, th), e) * 0.95
        f.pts.append(ML231Point(x: r * cos(th), y: r * sin(th), z: z, s: l == 1 ? 1.2 : 0.95, a: l == 1 ? 1 : 0.8))
      }
    }
    f.yaw = 0.8 * sin(a(1)) + 0.15; f.pitch = 0.45 + 0.15 * sin(a(2))
  case 5: // Gathering
    let fr = (ph * 3).truncatingRemainder(dividingBy: 1)
    let g = ml231Smooth(fr / 0.5) * (1 - ml231Smooth((fr - 0.72) / 0.28))
    for i in 0..<n {
      let p = ml231Fibonacci(n, i)
      let u = 2 * ml231Hash(i, 1) - 1, ph2 = ML231Tau * ml231Hash(i, 2)
      let rr = 1.0 + 0.35 * ml231Hash(i, 3)
      let sx = sqrt(1 - u * u) * cos(ph2) * rr, sy = u * rr, sz = sqrt(1 - u * u) * sin(ph2) * rr
      let gi = ml231Smooth(g * 1.7 - 0.7 * ml231Hash(i, 4))
      f.pts.append(ML231Point(x: ml231Lerp(sx, p.x, gi), y: ml231Lerp(sy, p.y, gi), z: ml231Lerp(sz, p.z, gi), s: ml231Lerp(0.8, 1, gi), a: ml231Lerp(0.4, 1, gi)))
    }
    f.yaw = a(2) + 0.3; f.pitch = 0.3
  case 6: // Listening
    let shells = 5
    var total = 0
    for sIdx in 0..<shells { total += (sIdx + 1) * (sIdx + 1) }
    for sIdx in 0..<shells {
      let rb = Double(sIdx + 1) / Double(shells)
      let cnt = max(6, n * (sIdx + 1) * (sIdx + 1) / total)
      for i in 0..<cnt {
        let p = ml231Fibonacci(cnt, i)
        let wave = sin(ML231Tau * 1.1 * rb - a(3))
        let r = rb + 0.09 * wave
        let b = pow(0.5 + 0.5 * wave, 1.6)
        let co = cos(Double(sIdx)), si = sin(Double(sIdx))
        f.pts.append(ML231Point(x: (p.x * co + p.z * si) * r, y: p.y * r, z: (-p.x * si + p.z * co) * r, s: 0.7 + 0.9 * b, a: 0.4 + 0.6 * b))
      }
    }
    f.yaw = a(1) + 0.2; f.pitch = 0.3
  case 7: // Linking
    let m = max(36, n / 3)
    for i in 0..<m {
      let p = ml231Fibonacci(m, i)
      let r = 0.55 + 0.45 * ml231Hash(i, 5)
      let w = 0.05 * sin(a(2) + ml231Hash(i, 6) * ML231Tau)
      f.pts.append(ML231Point(x: p.x * r + w, y: p.y * r + w * 0.7, z: p.z * r - w, s: 1.5, a: 1))
    }
    f.links = sqrt(14.0 / Double(m)) * 1.35
    f.yaw = a(1); f.pitch = 0.35
  default: // Solving
    let rings = 11
    var total = 0.0
    for j in 0..<rings { total += cos((Double(j) / Double(rings - 1) - 0.5) * Double.pi * 0.92) }
    for j in 0..<rings {
      let lat = (Double(j) / Double(rings - 1) - 0.5) * Double.pi * 0.92
      let rr = cos(lat)
      let cnt = max(6, Int(Double(n) * rr / total))
      let spin = a(Double(1 + j % 3)) * (j % 2 == 0 ? 1 : -1)
      for i in 0..<cnt {
        let th = ML231Tau * Double(i) / Double(cnt) + spin
        f.pts.append(ML231Point(x: rr * cos(th), y: sin(lat), z: rr * sin(th), s: 1.1, a: 1))
      }
    }
    f.yaw = 0.3 * sin(a(1)); f.pitch = 0.5
  }
  return f
}

// Draws one orb: rotate (yaw, pitch), perspective, size + opacity by depth.
func ml231DrawOrb(_ ctx: inout GraphicsContext, _ size: CGSize, _ kind: Int, _ ph: Double, _ n: Int, _ ink: Color, _ fade: Double = 1) {
  let fr = ml231OrbFrame(kind, ph, n)
  let R = Double(min(size.width, size.height)) * 0.38
  let cx = Double(size.width) / 2, cy = Double(size.height) / 2
  let base = R * 0.040 * sqrt(320.0 / Double(n))
  let cyw = cos(fr.yaw), syw = sin(fr.yaw), cp = cos(fr.pitch), sp = sin(fr.pitch)
  struct Q { var x: Double; var y: Double; var d: Double; var sc: Double; var s: Double; var a: Double }
  var qs: [Q] = []
  qs.reserveCapacity(fr.pts.count)
  for p in fr.pts {
    let x1 = p.x * cyw + p.z * syw
    let z1 = -p.x * syw + p.z * cyw
    let y2 = p.y * cp - z1 * sp
    let z2 = p.y * sp + z1 * cp
    let persp = 1 / (1 - 0.22 * z2)
    let d = ml231Clamp01((z2 + 1.2) / 2.4)
    qs.append(Q(x: cx + R * x1 * persp, y: cy - R * y2 * persp, d: d, sc: persp, s: p.s, a: p.a))
  }
  if fr.links > 0 {
    let thr = fr.links * R
    var path = Path()
    for i in 0..<qs.count {
      for j in (i + 1)..<qs.count {
        let dx = qs[i].x - qs[j].x, dy = qs[i].y - qs[j].y
        if dx * dx + dy * dy < thr * thr {
          path.move(to: CGPoint(x: qs[i].x, y: qs[i].y)); path.addLine(to: CGPoint(x: qs[j].x, y: qs[j].y))
        }
      }
    }
    ctx.stroke(path, with: .color(ink.opacity(0.28 * fade)), lineWidth: max(0.6, R * 0.009))
  }
  for q in qs {
    let r = base * (0.45 + 0.85 * q.d) * q.s * q.sc
    let al = (0.1 + 0.9 * pow(q.d, 1.3)) * q.a * fade
    ctx.fill(Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2)), with: .color(ink.opacity(al)))
  }
}


// Two designs drawn in one Canvas and cross-faded (with a little scale) so the orb morphs.
struct ML231DotOrb: View {
  var a: Int, b: Int, m: Double, ph: Double
  var n: Int = 190
  var ink: Color = .primary
  var body: some View {
    Canvas { g, size in
      var c = g
      let mid = CGPoint(x: size.width / 2, y: size.height / 2)
      if m < 0.999 {
        var ca = c
        ca.translateBy(x: mid.x, y: mid.y); ca.scaleBy(x: ml231Lerp(1, 1.12, m), y: ml231Lerp(1, 1.12, m)); ca.translateBy(x: -mid.x, y: -mid.y)
        ml231DrawOrb(&ca, size, a, ph, n, ink, 1 - m)
      }
      var cb = c
      cb.translateBy(x: mid.x, y: mid.y); cb.scaleBy(x: ml231Lerp(0.88, 1, m), y: ml231Lerp(0.88, 1, m)); cb.translateBy(x: -mid.x, y: -mid.y)
      ml231DrawOrb(&cb, size, b, ph, n, ink, m < 0.999 ? m : 1)
      _ = c
    }
  }
}


#endif
