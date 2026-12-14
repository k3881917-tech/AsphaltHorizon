import Foundation

struct Frame {
    var vp, mirror, camera: M4
    var env, view, fx, car, extra: V4
}
final class Rig {
    var orbit: Float = -0.83, lift: Float = 1.48, distance: Float = 6.34
    private var yaw: Float = 0

    func reset() {
        orbit = -0.83
        lift = 1.48
        distance = 6.34
    }
    func frames(_ r: Race, _ aspect: Float, _ dt: Float) -> (Frame, Frame) {
        let c = r.car, base = c.position.at(c.height)
        let look = r.screen == .photo || r.screen == .garage
        let angleScale = clamp(r.countdown / 2.5)
        let zoom = look ? 0.708 : 0.98 + clamp(c.speed / 130) * 0.13 + c.surge * 0.163 + c.shock * 0.058
        let slope = r.contact.road.slope * dot(forward(c.yaw), r.contact.road.dir)
        var eye: V3, target: V3
        if look {
            let rot = orbit + c.yaw + (r.screen == .garage ? sin(r.time * 0.17) * 0.34 : 0)
            eye =
                base + forward(rot).at(0) * (distance * (r.profile.car == .pickup ? 1.23 : 1)) + up
                * (lift + r.profile.car.focus - 0.55)
            target = base + up * r.profile.car.focus
            yaw = c.yaw
        } else {
            if r.elapsed < 0.08 { yaw = c.yaw }
            yaw = angle(yaw + angle(c.yaw - yaw) * min(dt * 7.75, 1))
            var rot = yaw + angleScale * 2.7
            if r.screen == .result { rot += min(2.5, r.resultTime * 0.85) }
            let f = forward(rot)
            let range: Float = 6.3 + angleScale + (r.profile.car == .pickup ? 1.32 : 0)
            eye = base - f.at(0) * range + up * (2.45 + (r.profile.car == .pickup ? 0.7 : 0) - slope * range)
            target = base + f.at(0) * 3 + up * (0.62 + slope * 3)
            let rumble = (c.shake + c.surge * 0.31) * 0.046
            eye += V3(sin(r.time * 72), cos(r.time * 90), 0) * rumble
        }
        let h = r.contact.road.h
        func reflect(_ p: V3) -> V3 { V3(p.x, 2 * h - p.y, p.z) }
        let mirror = M4.camera(reflect(eye), reflect(target), aspect: aspect, fov: zoom, flip: true)
        func frame(_ eye: V3, _ target: V3, _ flip: Bool) -> Frame {
            let z = unit(eye - target), x = unit(cross(up, z)), y = cross(z, x)
            let basis = M4(x: x.point(0), y: y.point(0), z: z.point(0), w: eye.point())
            let vp = flip ? mirror : M4.camera(eye, target, aspect: aspect, fov: zoom)
            let garage = r.screen == .garage
            let grove: Float =
                !garage && (r.district == .shrine || r.contact.road.d > r.map.total - 115) ? 1 : 0
            return Frame(
                vp: vp, mirror: mirror, camera: basis,
                env: V4(garage ? 0.6 : r.day, garage ? 0 : r.wet, garage ? 18 : r.time, tan(zoom / 2)),
                view: V4(aspect, flip ? 1 : 0, look ? 0 : c.shock, length(target - eye)),
                fx: V4(look ? 0 : c.surge, look ? 1 : 0, c.drift, c.impact),
                car: base.point(c.yaw), extra: V4(h, grove, r.screen == .garage ? 1 : 0, c.speed))
        }
        return (frame(eye, target, false), frame(reflect(eye), reflect(target), true))
    }
}
