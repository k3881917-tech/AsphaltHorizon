import Foundation

enum Workshop {
    static let trim = Surface(0x191c24, 0.28, 0.5, 0, 4)
    static let black = Surface(0x090c13, 0.58, 0.13)
    static let chrome = Surface(0xacb5c5, 0.19, 0.88)
    static let lamp = Surface(0xd1ebff, 0.14, 0.18, 3.8)
    static let tail = Surface(0xff1436, 0.19, 0.22, 1.9)
    static let glass = Surface(0x0d1520, 0.075, 0.42, 0, 3)
    static let badge = Surface(0xffffff, 0.23, 0.2, 0, 5)
    static let vent = Surface(0x11151b, 0.46, 0.4, 0, 19)
    static func body(_ car: Model, _ tune: Tuning, _ lod: Int) -> Mesh {
        let color = tune.paint == 0 ? car.stock : Tuning.palette[tune.paint]
        if car == .vector, let source = Mesh.resource("vector" + String(lod)) {
            for i in source.v.indices where source.v[i].p.w == 2 {
                source.v[i].color = rgb(color).point(0.18)
                source.v[i].p.w = 11
            }
            if tune.wing { wing(source, trim, 1.62, 1.26) }
            if tune.aero { source.box(V3(0, 0.096, -2.14), V3(1.95, 0.066, 0.32), trim) }
            return source
        }
        let paint = Surface(color, 0.205, 0.55, 0, car == .comet && tune.decals ? 2 : 11)
        let shell = Coachwork(car: car, tune: tune, lod: lod, paint: paint)
        shell.build()
        return shell.m
    }
    static func wing(_ m: Mesh, _ s: Surface, _ z: Float, _ h: Float) {
        for side: Float in [-1, 1] {
            m.box(V3(side * 0.62, h - 0.18, z - 0.09), V3(0.034, 0.39, 0.105), trim, pitch: -0.31)
            m.box(V3(side * 1.016, h, z), V3(0.028, 0.187, 0.39), s, pitch: -0.08)
        }
        m.box(V3(0, h, z), V3(2.04, 0.042, 0.308), s, pitch: -0.12)
        m.box(V3(0, h + 0.025, z + 0.152), V3(2.04, 0.032, 0.031), trim)
    }
    static func wheel(_ car: Model, _ t: Tuning, _ front: Bool, _ lod: Int) -> Mesh {
        let m = Mesh(), r = car.wheel, n = [72, 36, 19, 12][lod], w = car.rimDepth
        let tire = Surface(0x16181d, 0.72, 0.01, 0, 24), rubber = Surface(0x27282b, 0.56, 0)
        let stock: Int =
            car == .comet
            ? (front ? 0xb48a49 : 0x302a22) : (car == .volt || car == .pickup ? 0x292934 : 0x93633b)
        let rim = Surface(t.rims == 1 ? 0xd7dbe0 : (t.rims == 2 ? 0x282731 : stock), 0.23, 0.78, 0, 25)
        let axis = V3(1, 0, 0), lip: Float = car == .pickup ? 0.665 : 0.773
        func point(_ a: Float, _ radius: Float, _ d: Float) -> V3 {
            V3(d, cos(a) * r * radius, sin(a) * r * radius)
        }
        func ring(_ depth: Float, _ radius: Float, _ mat: Surface) {
            m.tube(axis * (-w * 0.5), axis * depth, r * radius, mat, n)
        }
        // Rounded shoulder, open rim, rotor and separate outer bead.
        m.grid(n, [16, 8, 5, 3][lod], tire) { u, v in
            let x = (v * 2 - 1)
            return point(tau * u, 1 - 0.178 * pow(abs(x), 7), w * x)
        }
        ring(w, 0.83, tire)
        ring(w + 0.001, lip, chrome)
        ring(w + 0.003, lip - 0.032, black)
        ring(w + 0.004, lip * 0.75, Surface(0x3f3d41, 0.46, 0.67))
        let cover = front && car == .comet && t.rims == 0
        if cover {
            ring(w + 0.012, lip * 0.915, rim); ring(w + 0.013, lip * 0.42, Surface(0x61492a, 0.35, 0.72))
        }
        let count = t.rims == 1 ? 10 : (car == .volt ? 13 : 6)
        if lod < 3 && !cover {
            for i in 0..<count {
                let a = tau * Float(i) / Float(count)
                let half: Float = car == .volt ? 0.012 : 0.029
                m.grid(lod == 0 ? 14 : 5, lod == 0 ? 12 : 4, rim) { u, v in
                    let depth = w + 0.018 + 0.013 * sin(tau * u) + 0.008 * sin(v * Float.pi)
                    let shaft = point(a, lip * (0.206 + 0.768 * v), depth)
                    let wing = V3(0, -sin(a), cos(a)) * (cos(tau * u) * half * (1.15 - 0.42 * v))
                    return shaft + wing
                }
            }
        }
        if lod < 2 {
            for j in 0...1 {
                let depth = w + (j == 0 ? Float(0.004) : 0.023)
                m.grid(n, 6, j == 0 ? rim : chrome) { u, v in
                    let radius = lip - Float(j) * 0.025 + sin(tau * v) * 0.02
                    return point(tau * u, radius, depth + cos(tau * v) * 0.006)
                }
            }
        }
        ring(w + 0.032, 0.224, rim)
        ring(w + 0.037, 0.117, black)
        ring(w + 0.039, 0.073, rim)
        if lod < 2 {
            for radius: Float in [0.845, 0.886, 0.942] {
                let depth = w * (1 - pow(max(0, (radius - 0.82) * 0.22), 1.1))
                m.grid(n, 1, rubber) { u, v in point(u * tau, radius + v * 0.009, depth) }
            }
            let holes = cover ? 36 : 24
            for i in 0..<holes {
                let a = tau * Float(i) / Float(holes)
                let p = point(a, cover ? 0.633 : 0.49, w + (cover ? 0.014 : 0.005))
                m.tube(p, p + axis * 0.002, cover ? 0.009 : 0.005, black, 6)
            }
            for i in 0..<6 {
                let p = point(tau * Float(i) / 6, 0.16, w + 0.033)
                m.tube(p, p + axis * 0.005, 0.009, chrome, 6)
            }
        }
        if lod == 0 {
            for i in 0..<68 {
                let a = tau * Float(i) / 68
                m.box(point(a, 1, 0), V3(w * 1.5, 0.002, 0.005), black, pitch: a)
            }
        }
        return m
    }
}

extension Model {
    var rimDepth: Float { self == .pickup ? 0.17 : (self == .comet ? 0.152 : 0.134) }
}

private struct Coachwork {
    let car: Model, tune: Tuning, lod: Int, paint: Surface
    let m = Mesh()
    let trim = Workshop.trim, black = Workshop.black, vent = Workshop.vent, glass = Workshop.glass
    var rows: Int { [160, 68, 35, 18][lod] }
    var cols: Int { [46, 22, 12, 8][lod] }
    var n: Int { [24, 12, 7, 4][lod] }
    var nose: Float { car.nose }
    var end: Float { car.tail }
    var truck: Bool { car == .pickup }
    var proto: Bool { car == .comet }
    var wedge: Bool { car == .corsa }
    var sedan: Bool { car == .kaze }
    var ev: Bool { car == .volt }
    var roof: Float { [1.044, 1.394, 1.15, 1.448, 1.117, 1.83, 1.255][car.rawValue] }
    // Front lip, bonnet at axle, waist and rear deck.
    var heights: V4 {
        switch car {
        case .comet: return V4(0.217, 0.50, 0.587, 0.684)
        case .kaze: return V4(0.718, 0.825, 0.90, 0.942)
        case .volt: return V4(0.612, 0.773, 0.921, 0.968)
        case .corsa: return V4(0.319, 0.622, 0.742, 0.802)
        case .pickup: return V4(1.094, 1.236, 1.147, 1.157)
        default: return V4(0.478, 0.698, 0.806, 0.838)
        }
    }
    func smooth(_ v: Float) -> Float { let t = clamp(v); return t * t * (3 - 2 * t) }
    func archDistance(_ z: Float) -> Float { min(abs(z - car.front), abs(z - car.rear)) }
    func radius(_ z: Float) -> Float {
        let d = archDistance(z), r = car.wheel + 0.046
        return d < r ? car.wheel + sqrt(max(0, r * r - d * d)) : 0.114
    }
    func width(_ z: Float) -> Float {
        let d = archDistance(z)
        let pinch = proto ? Float(0.012) : 0.066
        let taper = (proto ? Float(0.097) : 0.157) * pow(clamp(1 - (z - nose) / 0.67), 2)
        return car.beam - pinch * smooth((d - 0.22) / 0.74) - taper - 0.061
            * pow(clamp((z - end + 0.49) / 0.49), 2)
    }
    func top(_ x: Float, _ z: Float) -> V3 {
        let a = abs(x), h = heights
        let rise = clamp((z - nose) / (car.front - nose))
        let front = mix(h.x, h.y, rise * (1.46 - 0.46 * rise))
        let center = mix(mix(front, h.z, smooth((z - car.front) / 1.31)), h.w, smooth((z - 0.12) / 1.5))
        let wheel = exp(-pow(archDistance(z) / (proto ? 0.666 : 0.532), 2))
        let crown = (proto ? Float(0.29) : (wedge ? 0.183 : 0.107)) * wheel
        let flare = crown * smooth((a - 0.41) * 2.46)
        let roll = (proto ? Float(0.041) : 0.081) * pow(a, 14)
        // The lens sits on a nearly planar incline. Keep the fender bulge out
        // of the projector housing, then ease up into the wheel arch.
        let deck = (proto || wedge) ? smooth((z - nose - 0.448) / 0.38) : 1
        let lift = (proto ? Float(0.052) : 0.017) + 0.108 * rise * smooth((a - 0.18) / 0.31)
        let height = center + mix(lift, flare, deck) - roll + 0.019 * pow(a, 3)
        let guardH = radius(z) + 0.029
        let y = height + max(0, guardH - height) * smooth((a - 0.55) * 3.1)
        let curving = 0.116 * pow(a, 3) * pow(1 - rise, 3) - 0.141 * pow(a, 4) * smooth((z - end + 0.43) / 0.43)
        return V3(x * width(z) * 0.982, y, z + curving)
    }
    func side(_ s: Float, _ z: Float, _ t: Float) -> V3 {
        let p = top(s, z), y = mix(radius(z), p.y, t)
        let shoulder = 0.019 * sin(t * Float.pi * 0.7) - 0.0153713 * pow(t, 8)
        let belt = (proto ? Float(0) : 0.018) * exp(-pow((t - 0.76) * 18, 2))
        let shape = 0.034 * sin(t * Float.pi * 1.7 + 0.33) * sin(t * Float.pi)
        let waist =
            smooth((archDistance(z) - 0.412) / 0.36) * smooth((z - car.front) / 0.4)
            * smooth((car.rear - z) / 0.4)
        let carve = (proto ? 0.006 : 0.021) * waist * pow(sin(Float.pi * t), 2)
        let x =
            width(z) * (0.982 + shoulder + 0.02 * pow(t, 7) * (t - 1)) + belt - 0.041 * pow(1 - t, 4) - shape
            * 0.52 - carve
        return V3(s * x, y, p.z)
    }
    func strip(_ surface: Surface, _ thickness: Float, _ steps: Int, _ f: (Float) -> V3) {
        var a = f(0)
        for i in 1...steps {
            let b = f(Float(i) / Float(steps))
            m.tube(a, b, thickness, surface, 5, cap: false)
            a = b
        }
    }
    func build() {
        m.grid(cols, rows, paint, flip: true) { u, v in top(2 * u - 1, mix(nose, end, v)) }
        for s: Float in [-1, 1] {
            m.grid(max(4, cols / 2), rows, paint, flip: s < 0) { t, v in side(s, mix(nose, end, v), t) }
            for z in [car.front, car.rear] {
                m.grid(3, n + 4, black) { u, v in
                    let a = v * Float.pi, r = car.wheel + 0.044
                    return V3(s * (car.beam - 0.013 - u * 0.32), car.wheel + r * sin(a), z + r * cos(a))
                }
                m.grid(3, n + 4, truck ? trim : paint) { u, v in
                    let a = v * Float.pi, r = car.wheel + 0.027 + u * 0.036
                    let x = car.beam - 0.003 + 0.012 * sin(u * Float.pi)
                    return V3(x * s, car.wheel + r * sin(a), z + r * cos(a))
                }
            }
            flanks(s)
        }
        for z in [nose, end] {
            m.grid(cols, n, paint, flip: z == nose) { u, t in
                let x = 2 * u - 1, p = top(x, z)
                let edge = pow(abs(x), 6)
                let offset = (z == nose ? Float(-1) : 1) * 0.039 * sin(t * Float.pi) * (1 - edge)
                let lip =
                    (0.019 * sin(t * Float.pi * 0.7) - 0.0153713 * pow(t, 8) + 0.02 * pow(t, 7) * (t - 1))
                    * width(z)
                let crease = (proto ? Float(0) : 0.018) * exp(-pow((t - 0.76) * 18, 2))
                let shape = 0.034 * sin(t * Float.pi * 1.7 + 0.33) * sin(t * Float.pi)
                let dx = x * edge * (lip + crease - 0.041 * pow(1 - t, 4) - shape * 0.52)
                return V3(p.x + dx, mix(0.114, p.y, t), p.z + offset)
            }
        }
        m.box(V3(0, 0.123, (nose + end) / 2), V3(car.beam * 1.37, 0.051, end - nose - 0.035), black)
        if tune.aero {
            m.grid(cols, 4, trim) { u, v in
                let x = 2 * u - 1
                return V3(
                    x * car.beam * 0.966, 0.081 + v * 0.027, nose - 0.094 + 0.255 * pow(abs(x), 5) + v * 0.35)
            }
            m.box(V3(0, 0.092, nose + 0.295), V3(car.beam * 1.823, 0.045, 0.284), trim)
        }
        frontEnd()
        cabin()
        tail()
    }
    func flanks(_ s: Float) {
        let z0 = car.front + car.wheel + 0.057, z1 = car.rear - car.wheel - 0.057
        let length = z1 - z0
        if tune.aero {
            m.grid(cols, 4, trim) { u, v in
                let z = mix(z0, z1, u)
                let w = width(z) - 0.035 + 0.089 * sin(v * Float.pi)
                return V3(s * w, 0.074 + v * 0.082, z)
            }
        }
        let stripe: Surface = truck ? Surface(0xffa51b, 0.18, 0.52) : Surface(0x25a8e7, 0.18, 0.54)
        if tune.decals && (car == .rotary || ev || truck) {
            for t: Float in [0.145, 0.195] {
                m.grid(n, 2, stripe) { u, v in
                    let z = z0 + length * u
                    return side(s, z, t + v * 0.021) + V3(s * 0.006, 0, 0)
                }
            }
        }
        if truck && tune.decals {
            for i in 0..<3 {
                m.grid(4, n, stripe) { u, v in
                    let z = 0.107 + Float(i) * 0.188 + 0.49 * v + u * (i == 0 ? 0.36 : 0.074)
                    return side(s, z, v) + V3(s * 0.008, 0, 0)
                }
            }
        }
        if car == .rotary && tune.decals {
            m.grid(n, 1, stripe) { u, v in
                side(s, mix(z0, z1, u), 0.819 + v * 0.027) + V3(s * 0.006, 0, 0)
            }
        }
        if wedge && tune.decals {
            m.grid(n, 2, trim) { u, v in
                side(s, mix(z0, z1, u), 0.305 + v * 0.041) + V3(s * 0.004, 0, 0)
            }
        }
        if proto && tune.decals {
            for (z, w, h, tile): (Float, Float, Float, Int) in [
                (0.549, 0.196, 0.178, 0), (-0.41, 0.431, 0.133, 2),
            ] {
                let p = V3(s * 1.028, 0.385, z), x = V3(0, 0, -s * w), y = up * h
                m.quad(p - x - y, p + x - y, p + x + y, p - x + y, Workshop.badge, tile: tile)
            }
            m.box(V3(s * 1.021, 0.326, 0.186), V3(0.021, 0.385, 0.145), vent)
            m.box(V3(s * 1.021, 0.181, -0.244), V3(0.012, 0.117, 0.324), black)
        }
        if lod > 1 { return }
        let seam = Surface(0x141721, 0.48)
        for z in [z0 + 0.076, truck || ev ? 0.03 : z1 - 0.315, z1 - 0.14] {
            strip(seam, 0.004, n) { t in side(s, z + 0.064 * (1 - t), 0.082 + t * 0.91) + V3(s * 0.003, 0, 0) }
        }
        if !proto {
            strip(trim, 0.006, n) { u in
                let z = mix(z0 + 0.096, z1 - 0.12, u)
                return side(s, z, 0.09) + V3(s * 0.004, 0, 0)
            }
            if wedge {
                m.grid(13, 9, vent) { u, v in
                    let z = 0.362 + 0.412 * u + 0.23 * v
                    let t = 0.52 + 0.374 * v
                    return side(s, z, t) + V3(s * 0.008, 0, 0)
                }
            }
            let p = side(s, 0.438, 0.839)
            m.oval(p, V3(0.022, 0.021, 0.092), trim, n)
            if ev || truck { m.oval(side(s, -0.104, 0.839), V3(0.022, 0.021, 0.092), trim, n) }
            if wedge || car == .rotary {
                let z = wedge ? Float(0.66) : -0.746
                for i in 0..<3 {
                    let p = side(s, z + Float(i) * 0.067, 0.58)
                    m.box(p, V3(0.033, 0.242, 0.037), vent, pitch: -0.27)
                }
            }
        }
        let z = proto ? Float(-0.763) : -0.733
        let y = heights.z + (proto ? 0.21 : 0.096)
        let p = V3(s * (car.beam + 0.054), y, z)
        m.tube(V3(s * car.beam * 0.78, heights.z - 0.046, z + 0.022), p, 0.018, proto ? paint : trim, n)
        m.oval(p, V3(0.128, 0.061, 0.093), paint, n)
        m.oval(p + V3(0, 0, 0.068), V3(0.098, 0.044, 0.015), Workshop.chrome, n)
    }
    // Facets are sampled on the original bonnet, including its lateral curvature.
    // The gasket, reflector backing and glass therefore meet even on a wedge nose.
    func frontEnd() {
        let offset: Float = proto ? 0.0038 : 0.005
        func bumper(_ x: Float, _ y: Float, _ inset: Float) -> V3 {
            let u = x / (width(nose) * 0.982)
            let z = top(u, nose).z
            return V3(x, y, z - 0.045 - inset)
        }
        let grilleY: Float = proto ? 0.199 : (wedge ? 0.216 : 0.311)
        let grilleH: Float = proto ? 0.139 : (truck ? 0.244 : 0.166)
        let grilleW: Float = truck ? 0.754 : (proto ? 0.361 : 0.46)
        m.grid(cols, n, vent) { u, t in
            bumper((2 * u - 1) * grilleW * (0.937 + t * 0.063), grilleY + (t - 0.5) * grilleH, 0.008)
        }
        if sedan || truck {
            let w: Float = truck ? 0.585 : 0.344
            let y: Float = truck ? 0.571 : 0.53, h: Float = truck ? 0.473 : 0.154
            m.grid(cols, n, vent) { u, t in bumper((2 * u - 1) * (w - 0.046 + t * 0.046), y + h * t, 0.006) }
            if lod < 2 {
                for j in 0..<(truck ? 4 : 2) {
                    let k = Float(j)
                    m.box(bumper(0, y + h * 0.24 + k * 0.041, 0.012), V3(w * 1.72, 0.009, 0.012), trim)
                }
                if truck {
                    for i in -1...1 {
                        m.box(
                            bumper(Float(i) * 0.24, 0.987, 0.016), V3(0.096, 0.026, 0.018),
                            Surface(0xff9918, 0.17, 0.18, 3.8))
                    }
                } else {
                    m.box(bumper(0, 0.597, 0.026), V3(0.068, 0.05, 0.016), Workshop.tail)
                }
            }
        }
        for s: Float in [-1, 1] {
            let kind: Float = proto ? 14 : (ev ? 16 : (truck ? 17 : (wedge ? 18 : 15)))
            let lens = Surface(0x151b26, 0.085, 0.38, 0, kind)
            func point(_ u: Float, _ v: Float, _ pad: Float) -> V3 {
                if ev {
                    let x = 0.305 + 0.413 * u + 0.03 * v
                    let y = 0.486 + u * u * 0.098 + v * (0.058 + u * 0.071)
                    let base = bumper(x * s, y, pad)
                    let hood = top(s * (0.382 + 0.541 * u), nose + 0.014 + 0.367 * u * u)
                    return (base + (hood + up * pad - base) * v)
                }
                if proto || wedge || car == .rotary {
                    let a: Float = wedge ? 0.49 : 0.386
                    let b: Float = 0.91
                    let depth: Float = wedge ? 0.423 : 0.471
                    let base: Float = 0.026
                    let sweep: Float = wedge ? 0.08 : 0.029
                    let fraction = mix(a + 0.086 * v, b - 0.029 * v, u)
                    let z = nose + base + depth * v + sweep * pow(clamp(u), 2)
                    let convex: Float = 0.013 * sin(Float.pi * u) * sin(Float.pi * v)
                    return top(s * fraction, z) + up * (pad + convex)
                }
                let x: Float = truck ? 0.619 : 0.378
                let y: Float = truck ? 0.596 : 0.536
                let w: Float = truck ? 0.267 : 0.349
                let h: Float = truck ? 0.366 : 0.141
                return bumper(s * (x + w * u + 0.022 * v), y + v * h + 0.014 * u, pad)
            }
            // The dark border follows the lens perimeter, not the view direction.
            m.grid(n, n, black) { u, v in point(u * 1.065 - 0.0325, v * 1.086 - 0.043, offset) }
            m.grid(n, n, lens) { u, v in point(u, v, offset + 0.005) }
            if lod < 2 {
                for edge in [0, 1] {
                    strip(Workshop.chrome, 0.004, n) { t in point(t, Float(edge), offset + 0.006) }
                    strip(trim, 0.005, n) { t in point(Float(edge), t, offset + 0.006) }
                }
                if proto || wedge {
                    for i in 0..<6 {
                        let z = car.front + 0.052 * Float(i) - 0.201
                        m.grid(9, 1, trim) { u, v in top(s * (0.659 + 0.194 * u), z + v * 0.024) + up * 0.007 }
                    }
                }
            }
            let y: Float = proto ? 0.194 : 0.283
            let x: Float = proto ? 0.572 : (truck ? 0.834 : 0.611)
            let half: Float = proto ? 0.154 : (truck ? 0.121 : 0.113)
            let h: Float = proto ? 0.052 : 0.071
            m.grid(n, 4, vent) { u, v in bumper(s * (x + half * (2 * u - 1)), y + h * (2 * v - 1), 0.002) }
            if truck && tune.decals {
                m.grid(9, 3, Surface(0xff921b, 0.32, 0.5)) { u, v in
                    let x = 0.52 + u * 0.038
                    return top(s * x, nose + 0.022 + v * 1.15) + up * 0.016
                }
            }
            if sedan { m.box(bumper(s * 0.626, 0.447, 0.006), V3(0.105, 0.048, 0.012), Workshop.chrome) }
        }
        if ev {
            m.grid(n, 5, trim) { u, v in
                let x = (2 * u - 1) * 0.342
                return bumper(x, 0.508 + 0.056 * v + 0.063 * abs(x), 0.012)
            }
        }
        if tune.decals && (sedan || ev || truck || car == .rotary) {
            let length: Float = truck ? 1.415 : 1.168
            m.grid(cols, cols, trim) { u, v in
                let x = (2 * u - 1) * (ev || car == .rotary ? 0.33 + 0.211 * v : 0.66 - 0.109 * v)
                return top(x, nose + length * v + 0.026) + up * 0.007
            }
            if lod < 2 {
                for s: Float in [-1, 1] {
                    for i in 0..<4 {
                        m.grid(7, 3, vent) { u, v in
                            let z = nose + 0.622 + Float(i) * 0.061 + v * 0.036
                            return top(s * (0.138 + 0.263 * u), z) + up * 0.016
                        }
                    }
                }
            }
        }
        if proto && tune.decals {
            // The number and wordmark follow the curved hood.
            for (a, b, w, tile): (Float, Float, Float, Int) in [
                (0.525, 0.921, 0.182, 0), (0.155, 0.478, 0.356, 2),
            ] {
                let start = m.v.count
                m.grid(16, 8, Workshop.badge) { u, v in top((1 - 2 * u) * w, nose + mix(a, b, v)) + up * 0.008 }
                for i in start..<m.v.count {
                    m.v[i].mat.z *= 0.5; m.v[i].mat.w = (1 - m.v[i].mat.w + Float(tile / 2)) * 0.25
                }
            }
        }
    }

    func cabin() {
        // Longitudinal stations at windscreen foot, front roof bow, rear bow and glass sill.
        let stations: V4
        switch car {
        case .comet: stations = V4(-1.252, -0.305, 0.284, 1.237)
        case .pickup: stations = V4(-1.295, -0.663, 0.839, 1.016)
        case .volt: stations = V4(-1.221, -0.256, 0.522, 1.97)
        case .corsa: stations = V4(-1.078, -0.153, 0.613, 1.421)
        case .kaze: stations = V4(-1.045, -0.294, 0.686, 1.473)
        default: stations = V4(-1.032, -0.273, 0.378, 1.698)
        }
        let h = heights
        let half: Float = proto ? 0.639 : (truck ? 0.974 : 0.843)
        let width: Float = proto ? 0.417 : (truck ? 0.843 : 0.61)
        func roofline(_ u: Float, _ t: Float) -> V3 {
            let a = abs(u)
            let z = mix(stations.y, stations.z, t) + (0.069 - 0.132 * t) * a * a
            let y = roof - 0.064 * a * a - 0.026 * pow(2 * t - 1, 2)
            return V3(width * u, y, z)
        }
        func sill(_ u: Float, _ t: Float) -> V3 {
            let z = mix(stations.x, stations.w, t) + (1 - 2 * t) * abs(u) * 0.119
            return V3(half * u, top(u * half / car.beam, z).y - 0.038, z)
        }
        func windshield(_ u: Float, _ t: Float, _ end: Float) -> V3 {
            let p = sill(u, end), q = roofline(u, end)
            let bow = sin(t * Float.pi)
            return p + (q - p) * t + V3(0, bow * (proto ? 0.037 : 0.045), (end * 2 - 1) * 0.028 * bow)
        }
        func window(_ s: Float, _ u: Float, _ v: Float) -> V3 {
            let a = windshield(s, v, 0), b = windshield(s, v, 1)
            return a + (b - a) * u + V3(s * 0.032 * sin(u * Float.pi) * sin(v * Float.pi), 0, 0)
        }
        m.grid(cols, n, ev ? glass : paint) { u, v in roofline(2 * u - 1, v) }
        for e: Float in [0, 1] {
            m.grid(cols, n, glass) { u, v in windshield(2 * u - 1, v, e) }
            if lod < 2 {
                strip(trim, 0.013, n) { t in roofline(2 * t - 1, e) }
                strip(trim, 0.013, n) { t in windshield(2 * t - 1, 0.133, e) }
            }
        }
        for s: Float in [-1, 1] {
            m.grid(cols, n, glass) { u, v in window(s, u, v) }
            for e: Float in [0, 1] {
                strip(paint, e == 0 ? 0.034 : 0.062, n) { v in window(s, e, v) }
                strip(trim, 0.015, n) { u in window(s, u, e) }
            }
            let partition: Float = truck || ev ? 0.517 : 0.728
            strip(trim, 0.029, n) { v in window(s, partition, v) }
            if lod < 2 {
                let seat = V3(s * 0.276, h.z + 0.124, 0.196)
                m.box(seat, V3(0.382, 0.312, 0.125), black, pitch: -0.17)
                m.oval(seat + up * 0.163, V3(0.111, 0.084, 0.079), trim, n)
                m.box(seat - V3(0, 0, 0.066), V3(0.047, 0.221, 0.027), Surface(0xaa2425))
                let mirror = V3(s * half, heights.z + 0.038, -0.706)
                m.tube(mirror, mirror + V3(s * 0.208, 0.067, 0), 0.016, trim, 8)
            }
        }
        if lod < 2 {
            // Dark floor closes the painted body surface beneath the glass.
            m.grid(cols, n, black) { u, v in
                let x = (2 * u - 1) * (half - 0.036) / car.beam
                let z = mix(stations.x + 0.152, stations.w - 0.16, v)
                return top(x, z) + up * 0.008
            }
            m.oval(V3(0, h.z + 0.041, -0.541), V3(half * 0.906, 0.064, 0.18), trim, n)
            m.oval(V3(0.286, h.z + 0.089, -0.519), V3(0.181, 0.065, 0.116), black, n)
            m.box(V3(0.286, h.z + 0.106, -0.417), V3(0.188, 0.033, 0.016), Surface(0x5ca7a1, 0.4, 0, 0.34))
            let hub = V3(0.286, h.z + 0.121, -0.336)
            strip(trim, 0.017, n) { u in hub + V3(cos(u * tau), sin(u * tau), 0) * 0.131 }
            m.box(hub, V3(0.216, 0.035, 0.042), trim)
        }
        if truck {
            m.box(V3(0, 1.177, 1.884), V3(1.919, 0.103, 1.677), trim)
            for s: Float in [-1, 1] {
                m.box(V3(s * 0.954, 1.221, 1.886), V3(0.107, 0.178, 1.583), paint)
                let hub = V3(0.36 * s, 1.226, 1.894)
                m.tube(hub, hub + up * 0.226, 0.34, black, n)
                m.tube(hub + up * 0.226, hub + up * 0.24, 0.196, trim, n)
            }
        }
    }
    func tail() {
        let y = heights.w - 0.174
        if car == .rotary || wedge || proto {
            m.grid(cols, n, vent) { u, v in
                let x = (u * 2 - 1) * 0.86
                let fall = pow(abs(x), 4)
                return V3(x, y + (v - 0.5) * (0.228 - 0.08 * fall), end + 0.052 - 0.109 * fall)
            }
            if lod < 2 {
                for j in 0...7 {
                    let z = end - 0.844 + Float(j) * 0.078
                    m.grid(20, 2, trim) { u, v in top((2 * u - 1) * 0.488, z + 0.041 * v) + up * 0.007 }
                }
            }
        }
        for s: Float in [-1, 1] {
            let p = V3(s * (truck ? 0.815 : 0.616), y, end + 0.018)
            if ev || truck {
                m.box(p, V3(truck ? 0.177 : 0.44, truck ? 0.394 : 0.136, 0.037), black)
                m.box(
                    p + V3(0, 0, 0.023), V3(truck ? 0.131 : 0.419, truck ? 0.339 : 0.059, 0.018), Workshop.tail)
            } else {
                m.oval(p, V3(0.249, 0.114, 0.049), black, n)
                for k: Float in [-1, 1] {
                    let q = p + V3(0.103 * k, 0, 0.016), r: Float = sedan ? 0.081 : 0.07
                    m.tube(q, q + V3(0, 0, 0.048), r, Workshop.tail, n)
                    m.tube(q, q + V3(0, 0, 0.051), r * 0.618, Surface(0x7e1420, 0.21, 0.32), n)
                }
            }
            if !ev {
                let p = V3(s * car.pipe, 0.245, end)
                m.tube(p - V3(0, 0, 0.09), p + V3(0, 0, 0.098), 0.069, Workshop.chrome, n)
                m.tube(p, p + V3(0, 0, 0.101), 0.055, black, n)
            }
        }
        m.box(V3(0, 0.157, end - 0.031), V3(1.656, 0.131, 0.167), trim)
        for i in -3...3 {
            m.box(V3(Float(i) * 0.222, 0.123, end - 0.034), V3(0.014, 0.14, 0.295), black, pitch: -0.17)
        }
        if lod < 2 {
            for s: Float in [-1, 1] {
                m.box(V3(s * 0.607, 0.314, end + 0.034), V3(0.196, 0.036, 0.016), Surface(0x9a293e, 0.3))
            }
            m.box(V3(0, y + 0.116, end + 0.03), V3(0.36, 0.023, 0.014), Workshop.tail)
        }
        let h = proto ? y : y - 0.097
        m.quad(
            V3(-0.267, h - 0.091, end + 0.071), V3(0.267, h - 0.091, end + 0.071),
            V3(0.267, h + 0.091, end + 0.071), V3(-0.267, h + 0.091, end + 0.071), Workshop.badge,
            tile: proto ? 1 : 3)
        if ev && tune.wing {
            m.grid(cols, 4, trim) { u, v in
                let t = (u * 2 - 1) * 0.902
                return top(t, end - 0.149 + 0.148 * v) + up * (v * 0.046 + 0.006)
            }
        }
        if tune.wing && !ev {
            let z = end - 0.105, height = heights.w + (ev ? 0.176 : 0.312)
            if wedge || sedan {
                for s: Float in [-1, 1] {
                    m.grid(n, 6, paint) { u, v in
                        V3(
                            s * (0.866 - 0.021 * v), height - 0.39 + v * 0.393,
                            z - 0.347 + u * 0.412 + v * 0.091)
                    }
                }
                m.box(V3(0, height, z), V3(1.762, 0.05, 0.293), paint, pitch: -0.119)
            } else {
                Workshop.wing(m, proto ? paint : trim, z, height)
            }
        }
    }
}
