import Foundation

// Local space shared with the parked vehicle. All stationary parts are one GPU batch.
enum Studio {
    static func build() -> Mesh {
        let m = Mesh()
        let alloy = Surface(0x5c6978, 0.35, 0.76)
        let dark = Surface(0x161b23, 0.416, 0.42)
        let inset = Surface(0x080c10, 0.73)
        let lamp = Surface(0xc5eaff, 0.19, 0.17, 4.6)
        let led = Surface(0x5bdbff, 0.25, 0.28, 3.8)
        let tiles = Surface(0x49515d, 0.37, 0.45, 0, 20)
        let wall = Surface(0x243241, 0.7, 0.12)
        let windows = Surface(0x101d32, 0.29, 0.18, 0, 21)
        let red = Surface(0x842722, 0.41, 0.45)
        m.box(V3(0, -0.17, 0), V3(23, 0.16, 23), tiles)
        m.tube(V3(0, -0.11, 0), V3.zero, 4.06, tiles, 176)
        func arc(_ r: Float, _ w: Float, _ y: Float, _ a: Float, _ b: Float, _ mat: Surface) {
            m.grid(max(3, Int((b - a) * 180)), 1, mat) { u, v in
                let t = tau * mix(a, b, u)
                let radius = r + w * v
                return V3(cos(t) * radius, y, sin(t) * radius)
            }
        }
        arc(3.43, 0.46, 0.003, 0, 1, alloy)
        arc(3.47, 0.117, 0.004, 0, 1, inset)
        arc(3.91, 0.058, 0.004, 0, 1, dark)
        for i in 0..<48 {
            let a = Float(i) / 48
            arc(3.48, 0.094, 0.006, a, a + 0.0168, led)
            arc(3.605, 0.279, 0.005, a, a + 0.00052, dark)
            arc(3.72, 0.026, 0.005, a + 0.009, a + 0.0105, inset)
        }
        m.box(V3(0, 6.42, 0), V3(22.5, 0.22, 22.5), inset)
        for i in -3...3 {
            let x = Float(i) * 3
            m.box(V3(x, 6.19, 0), V3(0.23, 0.38, 22), alloy)
            for s: Float in [-1, 1] {
                m.box(V3(x, 5.966, s * 4.82), V3(0.38, 0.103, 4.3), dark)
                m.box(V3(x, 5.896, s * 4.82), V3(0.238, 0.037, 4.17), lamp)
            }
        }
        for i in 0..<4 {
            let bay = Mesh()
            bay.box(V3(0, 3.12, -10.97), V3(22, 6.49, 0.15), wall)
            bay.box(V3(0, 2.95, -10.85), V3(18, 3.91, 0.08), windows)
            for j in -9...9 {
                let x = Float(j)
                bay.box(V3(x, 2.96, -10.75), V3(0.043, 4.02, 0.074), dark)
                if j % 3 == 0 {
                    bay.box(V3(x, 3, -10.57), V3(0.177, 6.32, 0.23), dark)
                    bay.box(V3(x, 3, -10.42), V3(0.238, 6.32, 0.048), alloy)
                    bay.box(V3(x, 2.59, -10.386), V3(0.058, 1.56, 0.025), led)
                    bay.box(V3(x, 1.78, -10.38), V3(0.253, 0.11, 0.024), dark)
                }
                if j % 3 == 1 {
                    bay.box(V3(x + 0.48, 4.1, -9.6), V3(2.42, 0.143, 0.421), dark)
                    bay.box(V3(x + 0.48, 4, -9.544), V3(2.31, 0.07, 0.395), lamp)
                    for dx: Float in [-0.88, 0.88] {
                        bay.tube(V3(x + dx + 0.48, 4.14, -9.6), V3(x + dx + 0.48, 6.41, -9.6), 0.012, alloy, 5)
                    }
                }
            }
            for j in 0...4 {
                bay.box(V3(0, 1 + Float(j) * 0.974, -10.724), V3(18.21, 0.063, 0.12), dark)
            }
            for z: Float in [-10.26, -9.873] {
                bay.tube(V3(-11, 5.2, z), V3(11, 5.2, z), 0.126, alloy, 14)
            }
            for x: Float in [-7.34, 1.6, 7.63] {
                bay.box(V3(x, 0.58, -9.66), V3(2.4, 1.245, 0.896), dark)
                bay.box(V3(x, 1.22, -9.66), V3(2.46, 0.087, 0.94), alloy)
                for k in 0...5 {
                    let y = 0.083 + Float(k) * 0.187
                    bay.box(V3(x, y, -9.18), V3(2.303, 0.169, 0.058), x > 4 ? dark : red)
                    bay.box(V3(x, y + 0.051, -9.145), V3(1.692, 0.014, 0.034), alloy)
                }
                bay.box(V3(x, 1.396, -9.5), V3(0.116, 0.31, 0.126), red)
                bay.box(V3(x, 1.62, -9.53), V3(0.22, 0.69, 0.117), dark)
                bay.box(V3(x, 1.88, -9.52), V3(1.334, 0.746, 0.13), inset)
                bay.box(V3(x, 1.88, -9.446), V3(1.28, 0.701, 0.023), Surface(0x335463, 0.4, 0.2, 0.91))
                for k in 0...8 {
                    bay.box(V3(x - 0.438, 1.637 + Float(k) * 0.062, -9.428), V3(0.24, 0.01, 0.013), led)
                }
            }
            for x: Float in [-5.03, -4.18, -2.62, 4.17] {
                for j in 0..<(x < -4 ? 5 : 3) {
                    let hub = V3(x, Float(j) * 0.265 - 0.053, -9.55)
                    bay.tube(hub, hub + up * 0.25, 0.391, inset, 22)
                    bay.tube(hub + up * 0.235, hub + up * 0.255, 0.266, alloy, 22)
                    bay.tube(hub + up * 0.235, hub + up * 0.257, 0.232, dark, 22)
                    for y: Float in [0.049, 0.13, 0.194] {
                        bay.tube(hub + up * y, hub + up * (y + 0.012), 0.394, dark, 22, cap: false)
                    }
                }
            }
            m.append(bay, .pose(.zero, Float(i) * tau / 4))
        }
        return m
    }
}
