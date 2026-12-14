import Foundation

// Shared with Racing.metal. Four aligned float4 values, no Swift Bool in the ABI.
struct Vertex {
    var p: V4, n: V4, color: V4, mat: V4
}
struct Surface {
    let c: V4
    let m: V2
    let kind: Float
    init(_ color: Int, _ rough: Float = 0.56, _ metal: Float = 0, _ glow: Float = 0, _ id: Float = 0) {
        c = rgb(color).point(rough)
        m = V2(metal, glow)
        kind = id
    }
    func vertex(_ p: V3, _ n: V3, _ uv: V2 = .zero, _ ao: Float = 1) -> Vertex {
        Vertex(p: p.point(kind), n: n.point(ao), color: c, mat: V4(m.x, m.y, uv.x, uv.y))
    }
}
final class Mesh {
    var v = [Vertex]()
    init(_ data: [Vertex] = []) { v = data }
    func append(_ mesh: Mesh, _ pose: M4 = M4()) {
        for var a in mesh.v {
            a.p = (pose * a.p.xyz.point()).xyz.point(a.p.w)
            a.n = (pose * a.n.xyz.point(0)).xyz.point(a.n.w)
            v.append(a)
        }
    }
    func quad(_ a: V3, _ b: V3, _ c: V3, _ d: V3, _ s: Surface, _ normal: V3? = nil, tile: Int = 0) {
        let n = normal ?? unit(cross(b - a, d - a))
        let u = Float(tile % 2) * 0.5, t = Float(tile / 2) * 0.25
        let a0 = s.vertex(a, n, V2(u + 0.001, t + 0.249))
        let b0 = s.vertex(b, n, V2(u + 0.499, t + 0.249))
        let c0 = s.vertex(c, n, V2(u + 0.499, t + 0.001))
        let d0 = s.vertex(d, n, V2(u + 0.001, t + 0.001))
        v.append(contentsOf: [a0, b0, c0, a0, c0, d0])
    }
    func box(_ p: V3, _ size: V3, _ s: Surface, yaw: Float = 0, pitch: Float = 0, roll: Float = 0) {
        let m = M4.pose(p, yaw, pitch, roll)
        let x = m.x.xyz * (size.x * 0.5), y = m.y.xyz * (size.y * 0.5), z = m.z.xyz * (size.z * 0.5)
        for (u, v, w) in [(x, y, z), (y, z, x), (z, x, y)] {
            let a = p - u - v, b = p + u - v, c = p + u + v, d = p - u + v
            quad(a + w, b + w, c + w, d + w, s)
            quad(b - w, a - w, d - w, c - w, s)
        }
    }
    func tube(
        _ a: V3, _ b: V3, _ r: Float, _ s: Surface, _ count: Int = 12, end: Float? = nil, cap: Bool = true
    ) {
        let z = unit(b - a), x = unit(cross(z, abs(z.y) > 0.96 ? V3(1, 0, 0) : up)), y = cross(z, x)
        var n = x
        for i in 1...count {
            let w = tau * Float(i) / Float(count), q = x * cos(w) + y * sin(w)
            let p0 = a + n * r, p1 = a + q * r, p2 = b + q * (end ?? r), p3 = b + n * (end ?? r)
            let v0 = s.vertex(p0, n), v1 = s.vertex(p1, q), v2 = s.vertex(p2, q), v3 = s.vertex(p3, n)
            v.append(contentsOf: [v0, v1, v2, v0, v2, v3])
            if cap {
                v.append(contentsOf: [
                    s.vertex(a, -z), s.vertex(p1, -z), s.vertex(p0, -z),
                    s.vertex(b, z), s.vertex(p3, z), s.vertex(p2, z),
                ])
            }
            n = q
        }
    }
    // Smooth patch with shared per-sample normals. Winding is adjusted by the material for two-sided parts.
    func grid(_ columns: Int, _ rows: Int, _ s: Surface, flip: Bool = false, _ fn: (Float, Float) -> V3) {
        var points = [V3](), verts = [Vertex]()
        let stride = columns + 1
        for j in 0...rows {
            for i in 0...columns { points.append(fn(Float(i) / Float(columns), Float(j) / Float(rows))) }
        }
        for j in 0...rows {
            for i in 0...columns {
                let k = j * stride + i
                let a = points[i < columns ? k + 1 : k] - points[i > 0 ? k - 1 : k]
                let b = points[j < rows ? k + stride : k] - points[j > 0 ? k - stride : k]
                let n = unit(cross(a, b)) * (flip ? Float(-1) : 1)
                verts.append(s.vertex(points[k], n, V2(Float(i) / Float(columns), Float(j) / Float(rows))))
                if i > 0 && j > 0 {
                    let x = verts[k - stride - 1], y = verts[k - stride], z = verts[k], w = verts[k - 1]
                    v.append(contentsOf: [x, y, z, x, z, w])
                }
            }
        }
    }
    func oval(_ p: V3, _ r: V3, _ s: Surface, _ count: Int = 10) {
        grid(count, max(3, count / 2), s) { u, t in
            let a = u * tau, b = (t - 0.5) * Float.pi * 0.999
            return p + V3(sin(a) * cos(b), sin(b), cos(a) * cos(b)) * r
        }
    }
    static func resource(_ name: String) -> Mesh? {
        #if os(Linux) || os(macOS)
            let url = URL(fileURLWithPath: "Resources/" + name + ".mesh")
        #else
            guard let url = Bundle.main.url(forResource: name, withExtension: "mesh") else { return nil }
        #endif
        guard let data = try? Data(contentsOf: url), data.count % MemoryLayout<Vertex>.stride == 0 else {
            return nil
        }
        var vertices = [Vertex](
            repeating: Surface(0).vertex(.zero, up), count: data.count / MemoryLayout<Vertex>.stride)
        _ = vertices.withUnsafeMutableBytes { data.copyBytes(to: $0) }
        return Mesh(vertices)
    }
}
