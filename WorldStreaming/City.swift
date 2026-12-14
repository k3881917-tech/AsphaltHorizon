import Foundation

struct Chunk {
    let index: Int, row: Int, range: Range<Int>, center: V3
}
final class City {
    let map: Tokyo
    var chunks = [Chunk]()
    let barrier = Mesh.resource("barrier0")
    let stone = Surface(0x697176, 0.82), steel = Surface(0x656773, 0.38, 0.6)
    let neon = Surface(0xbff9ff, 0.21, 0.21, 2.4, 10)
    let wood = Surface(0x4d302e, 0.86)
    let glow = Surface(0xffcc79, 0.23, 0.14, 3.8)
    let road = Surface(0x434047, 0.47, 0, 0, 1)
    let white = Surface(0xdce1d7, 0.45, 0.16)
    init(_ map: Tokyo) {
        self.map = map
        for (row, line) in map.routes.enumerated() {
            for i in stride(from: 0, to: line.count - 1, by: 16) {
                let end = min(i + 16, line.count - 1)
                chunks.append(
                    Chunk(index: chunks.count, row: row, range: i..<end, center: line[(i + end) / 2].center))
            }
        }
    }
    func build(_ chunk: Chunk) -> Mesh {
        let line = map.routes[chunk.row], m = Mesh()
        var rng = Seed(chunk.index)
        for i in chunk.range {
            let a = line[i], b = line[i + 1], w = a.half, v = b.half, yaw = a.dir.yaw
            let grove = a.district == .shrine || (chunk.row == 0 && a.d > map.total - 115)
            let h: Float = chunk.row == 0 ? 0 : -0.012
            m.quad(a.offset(-w, h), a.offset(w, h), b.offset(v, h), b.offset(-v, h), road, up)
            let sea = a.district == .bay || a.district == .motorway
            if !sea {
                // Skirts face outwards from the road; the grid uses one level at intersections.
                for side: Float in [-1, 1] {
                    let s = Surface(grove ? 0x43583c : 0x505260, 0.78)
                    m.quad(
                        a.offset(w * side, -0.05), a.offset((w + 30) * side, -0.15),
                        b.offset((v + 30) * side, -0.15), b.offset(v * side, -0.05), s, up)
                }
            } else {
                m.box(
                    (a.center + b.center) * 0.5 - up * 0.69, V3(w * 2, 1.26, length(a.p - b.p) + 0.4), stone,
                    yaw: yaw, pitch: a.slope)
            }
            if a.junction { continue }
            for side: Float in [-1, 1] {
                let edge = w * side, next = v * side
                let strip: Float = 0.16 * side
                let l = edge - strip * 4, r = next - strip * 4
                m.quad(
                    a.offset(l, 0.014), a.offset(l + strip, 0.014), b.offset(r + strip, 0.014),
                    b.offset(r, 0.014), white, up)
                if i % 2 == 0 {
                    let lane: Float = side * (w > 10 ? 2.45 : 0.11)
                    m.quad(
                        a.offset(lane, 0.015), a.offset(lane + strip, 0.015), b.offset(lane + strip, 0.015),
                        b.offset(lane, 0.015), white, up)
                }
                let mid = (a.offset(edge) + b.offset(next)) * 0.5
                let rail = grove ? wood : steel
                m.box(mid + up * 0.53, V3(0.13, 0.23, length(a.p - b.p) + 0.18), rail, yaw: yaw, pitch: a.slope)
                m.box(a.offset(edge, 0.39), V3(0.16, 0.78, 0.16), rail, yaw: yaw)
                if grove {
                    for _ in 0..<7 {
                        let p =
                            a.offset(edge + side * rng.get(0.61, 1.35), rng.get(0.47, 1.15)) + a.dir.at(0)
                            * rng.get(0, 5)
                        m.oval(p, V3(1.33, rng.get(0.91, 1.69), 1.53), Surface(0x375323, 0.87, 0, 0, 7), 6)
                    }
                    m.box(mid + up * 0.95, V3(0.18, 0.16, 5.6), wood, yaw: yaw, pitch: a.slope)
                    if i % 3 == 0 {
                        tree(m, a.offset(edge + side * 1.35), &rng)
                        lantern(m, a.offset(edge - side * 0.45), yaw)
                    }
                    for _ in 0..<7 {
                        let p = a.offset(rng.get(0, w) * side, 0.023) + a.dir.at(tan(a.slope)) * rng.get(0, 4)
                        m.box(p, V3(0.086, 0.004, 0.046), Surface(0xffadc7), yaw: rng.get(0, tau))
                    }
                } else if i % 6 == 0 {
                    let p = a.offset(edge, 0)
                    let tip = a.offset(edge - 2 * side, 7.3)
                    m.tube(p, p + up * 7, 0.088, steel, 7)
                    m.tube(p + up * 7, tip, 0.067, steel, 7)
                    m.box(tip, V3(1.52, 0.099, 0.29), glow, yaw: yaw)
                }
                if a.district == .neon || (a.district == .motorway && side < 0) {
                    if i % 5 == 0 {
                        let height = rng.get(16, 87), x = edge + side * 15
                        let block = a.offset(x, height / 2 - 3)
                        let mat = Surface(i % 2 == 0 ? 0x304355 : 0x524f65, 0.28, 0.44, 0, 6)
                        m.box(block, V3(22, height, 22), mat, yaw: yaw)
                        m.box(block + up * (height * 0.5), V3(9, 4, 8), steel, yaw: yaw)
                        let p = a.offset(edge + side * 3.86, 8)
                        let u = a.dir.at(0) * side * 5, y = up * 2.52
                        m.quad(
                            p - u - y, p + u - y, p + u + y, p - u + y, Surface(0xffffff, 0.26, 0.12, 1.22, 13),
                            tile: 4 + i / 5 % 4)
                        m.box(p - up * 4.22, V3(0.25, 0.21, 21.8), neon, yaw: yaw)
                    }
                }
                if a.district == .bay {
                    let k = a.d - map.starts[3]
                    let support = abs(wrap(k + 150, 300) - 150)
                    let top: Float = 8 + pow(1 - support / 150, 2) * 29
                    let end: Float =
                        8 + pow(1 - abs(wrap(k + length(b.p - a.p) + 150, 300) - 150) / 150, 2) * 29
                    m.tube(a.offset(edge, top), b.offset(next, end), 0.17, neon, 7)
                    if i % 2 == 0 { m.tube(a.offset(edge, 0), a.offset(edge, top), 0.059, steel, 5) }
                    if support < 2.6 {
                        m.box(a.offset(edge, 13), V3(1.4, 50, 2), white, yaw: yaw)
                        m.box(a.offset(0, 32), V3(26, 1.7, 1.63), white, yaw: yaw)
                    }
                    if k < 200 && i % 3 == 0 {
                        for j in 0..<3 {
                            let s = Surface([0xdb4322, 0x345f89, 0xcfa03c][(i / 3 + j) % 3], 0.49, 0.3)
                            m.box(
                                a.offset(edge + side * 6, 1.42 + Float(j) * 2.87), V3(3.4, 2.83, 12), s,
                                yaw: yaw)
                        }
                    }
                }
                if a.district == .garage && !grove && w > 28 {
                    if let barrier, i % 4 == 0 {
                        m.append(barrier, M4.pose(a.offset(edge - side * 0.5), yaw + Float.pi / 2))
                    }
                    m.box(a.offset(edge * 0.75, 0.013), V3(7, 0.019, 0.146), white, yaw: yaw)
                    if i % 7 == 0 {
                        m.box(a.offset(edge + side * 6, 2.75), V3(11, 5.6, 32), Surface(0x383c46), yaw: yaw)
                        m.box(a.offset(edge + side * 0.5, 4.7), V3(1.5, 0.24, 32), neon, yaw: yaw)
                    }
                }
            }
            if a.district == .motorway {
                let p = (a.center + b.center) * 0.5 + a.dir.right.at(0) * 16
                m.box(p + up * 7, V3(15, 1, length(a.p - b.p) + 0.3), stone, yaw: yaw, pitch: a.slope)
                m.box(p + up * 7.61, V3(14, 0.22, 5.9), steel, yaw: yaw, pitch: a.slope)
                if i % 4 == 0 { m.tube(a.offset(16, -26), a.offset(16, 7), 1.16, stone, 10) }
            }
            if a.district == .shrine && i % 53 == 18 {
                let red = Surface(0xce3c1b, 0.42)
                for side: Float in [-1, 1] {
                    m.tube(a.offset(side * w, 0), a.offset(side * (w - 0.18), 7.6), 0.35, red, 12)
                }
                m.box(a.offset(0, 6.12), V3(19, 0.42, 0.5), red, yaw: yaw)
                m.box(a.offset(0, 7.35), V3(21, 0.62, 0.65), red, yaw: yaw)
                m.box(a.offset(0, 7.8), V3(22, 0.31, 0.88), wood, yaw: yaw)
            }
            if chunk.row == 0 && a.d <= map.starts[2] + 100 && b.d > map.starts[2] + 100 {
                let first = map.point(map.starts[2] + 100), last = map.point(map.starts[2] + 116)
                m.quad(
                    first.offset(2.4, 0.021), first.offset(7.6, 0.021), last.offset(7.6, 2.56),
                    last.offset(2.4, 2.56), Surface(0xec7530, 0.45, 0.4), up)
            }
        }
        return m
    }
    func lantern(_ m: Mesh, _ p: V3, _ yaw: Float) {
        m.box(p + up * 0.24, V3(0.66, 0.5, 0.66), stone, yaw: yaw)
        m.tube(p + up * 0.36, p + up * 1.91, 0.195, stone, 8)
        m.box(p + up * 1.9, V3(0.8, 0.158, 0.8), stone, yaw: yaw)
        m.box(p + up * 2.23, V3(0.54, 0.6, 0.54), glow, yaw: yaw)
        for x: Float in [-0.28, 0.28] {
            for z: Float in [-0.28, 0.28] {
                m.box(p + V3(x, 2.21, z), V3(0.086, 0.67, 0.086), stone)
            }
        }
        m.tube(p + up * 2.52, p + up * 2.95, 0.81, stone, 6, end: 0.14)
        m.oval(p + up * 3.01, V3(repeating: 0.126), stone, 6)
    }
    func tree(_ m: Mesh, _ p: V3, _ rng: inout Seed) {
        let fork = p + V3(rng.get(-0.9, 0.9), 2.85, 0)
        m.tube(p - up * 0.2, fork, 0.48, wood, 8, end: 0.31)
        for j in 0..<8 {
            let a = Float(j) * tau / 8
            let t = fork + forward(a).at(0) * rng.get(2.4, 5) + up * rng.get(0.65, 2.4)
            let branch = (fork + t) * 0.5 - up * 0.31
            m.tube(fork, branch, 0.23, wood, 6, end: 0.12)
            m.tube(branch, t, 0.125, wood, 6, end: 0.049)
            for i in 0..<4 {
                let q = t + V3(rng.get(-1.6, 1.6), rng.get(-0.43, 1.22), rng.get(-1.9, 1.9))
                let s = Surface([0xffccdb, 0xf6a7bd, 0xffe6ec, 0xe793aa][i], 0.79, 0, 0, 7)
                m.oval(q, V3(rng.get(1.6, 2.9), rng.get(0.88, 1.82), 2.52), s, 7)
                if i % 2 == 0 {
                    let twig = q - up * 0.71
                    m.tube(t, twig, 0.065, wood, 5, end: 0.022)
                    m.oval(twig, V3(1.65, 0.88, 1.29), s, 6)
                }
            }
        }
    }
}
