import Foundation

typealias V2 = SIMD2<Float>
typealias V3 = SIMD3<Float>
typealias V4 = SIMD4<Float>
let up = V3(0, 1, 0)
let tau = Float.pi * 2
func dot(_ a: V2, _ b: V2) -> Float { a.x * b.x + a.y * b.y }
func dot(_ a: V3, _ b: V3) -> Float { a.x * b.x + a.y * b.y + a.z * b.z }
func cross(_ a: V3, _ b: V3) -> V3 { V3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
func length(_ v: V2) -> Float { sqrt(dot(v, v)) }
func length(_ v: V3) -> Float { sqrt(dot(v, v)) }
func unit(_ v: V2) -> V2 { v / max(0.000001, length(v)) }
func unit(_ v: V3) -> V3 { v / max(0.000001, length(v)) }
func clamp(_ x: Float, _ low: Float = 0, _ high: Float = 1) -> Float { max(low, min(x, high)) }
func forward(_ a: Float) -> V2 { V2(sin(a), -cos(a)) }
func wrap(_ x: Float, _ period: Float) -> Float { x - period * floor(x / period) }
func angle(_ x: Float) -> Float { wrap(x + .pi, tau) - .pi }
func mix(_ a: Float, _ b: Float, _ w: Float) -> Float { a + (b - a) * w }
func rgb(_ n: Int) -> V3 { V3(Float(n >> 16 & 255), Float(n >> 8 & 255), Float(n & 255)) / 255 }
extension SIMD2 where Scalar == Float {
    var right: V2 { V2(-y, x) }
    var yaw: Float { atan2(x, -y) }
    func at(_ h: Float) -> V3 { V3(x, h, y) }
}
extension SIMD3 where Scalar == Float {
    var xz: V2 { V2(x, z) }
    func point(_ w: Float = 1) -> V4 { V4(x, y, z, w) }
}
extension SIMD4 where Scalar == Float {
    var xyz: V3 { V3(x, y, z) }
}
struct M4 {
    var x = V4(1, 0, 0, 0), y = V4(0, 1, 0, 0), z = V4(0, 0, 1, 0), w = V4(0, 0, 0, 1)
    static func * (a: M4, b: V4) -> V4 {
        let c = a.x * b.x + a.y * b.y
        return c + a.z * b.z + a.w * b.w
    }
    static func * (a: M4, b: M4) -> M4 { M4(x: a * b.x, y: a * b.y, z: a * b.z, w: a * b.w) }
    static func pose(_ p: V3, _ yaw: Float = 0, _ pitch: Float = 0, _ roll: Float = 0) -> M4 {
        let r = forward(yaw).right.at(0)
        let f = forward(yaw).at(0) * cos(pitch) + up * sin(pitch)
        let u = cross(r, f)
        return M4(
            x: (r * cos(roll) + u * sin(roll)).point(0), y: (u * cos(roll) - r * sin(roll)).point(0),
            z: (-f).point(0), w: p.point())
    }
    static func camera(_ eye: V3, _ target: V3, aspect: Float, fov: Float, flip: Bool = false) -> M4 {
        let z = unit(eye - target), x = unit(cross(up, z)), y = cross(z, x)
        let v = M4(
            x: V4(x.x, y.x, z.x, 0), y: V4(x.y, y.y, z.y, 0), z: V4(x.z, y.z, z.z, 0),
            w: V4(-dot(x, eye), -dot(y, eye), -dot(z, eye), 1))
        let s = 1 / tan(fov * 0.5), d: Float = -800 / (800 - Float(0.09))
        let p = M4(
            x: V4(s / aspect, 0, 0, 0), y: V4(0, flip ? -s : s, 0, 0), z: V4(0, 0, d, -1),
            w: V4(0, 0, d * 0.09, 0))
        return p * v
    }
}
struct Seed {
    var value: UInt32
    init(_ n: Int) { value = UInt32(truncatingIfNeeded: n) &* 71397 &+ 13 }
    mutating func get(_ lo: Float = 0, _ hi: Float = 1) -> Float {
        value = value &* 1664525 &+ 1013904223
        return mix(lo, hi, Float(value >> 8) / 16777216)
    }
}
