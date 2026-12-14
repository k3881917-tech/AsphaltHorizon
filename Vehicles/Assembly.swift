import Foundation
struct Part {
    var mesh: Mesh, matrix: M4
}
struct Assembly {
    let model: Model
    let canopy: Mesh, body: Mesh, front: Mesh, rear: Mesh, caliper: Mesh
    init(_ model: Model, _ tune: Tuning, _ lod: Int) {
        self.model = model
        body = Workshop.body(model, tune, lod)
        // The player has a second pass for laminated glass. Merged traffic stays opaque.
        canopy = Mesh(body.v.filter { $0.p.w == 3 })
        for i in canopy.v.indices { canopy.v[i].p.w = 22 }
        if !canopy.v.isEmpty { body.v.removeAll { $0.p.w == 3 } }
        front = Workshop.wheel(model, tune, true, lod)
        rear = Workshop.wheel(model, tune, false, lod)
        caliper = Mesh()
        let x = model.rimDepth + 0.010
        if !(model == .comet && tune.rims == 0) {
            caliper.box(
                V3(x, 0.051, 0.155), V3(0.008, 0.159, 0.065), Surface(0xf43223, 0.28, 0.46), pitch: 0.28)
        }
    }
    func parts(_ pose: M4, _ chassis: M4, steer: Float, spin: Float) -> [Part] {
        var list = [Part(mesh: body, matrix: chassis)]
        for side: Float in [-1, 1] {
            for z in [model.front, model.rear] {
                let yaw = (side < 0 ? Float.pi : 0) + (z < 0 ? steer * 0.41 : 0)
                let hub = pose * M4.pose(V3(model.track * side, model.wheel, z), yaw)
                let wheel = hub * M4.pose(.zero, 0, spin * side)
                list.append(Part(mesh: z < 0 ? front : rear, matrix: wheel))
                list.append(Part(mesh: caliper, matrix: hub))
            }
        }
        if !canopy.v.isEmpty { list.append(Part(mesh: canopy, matrix: chassis)) }
        return list
    }
    func merged(glass: Bool = false) -> Mesh {
        let m = Mesh()
        for p in parts(M4(), M4(), steer: 0, spin: 0) { m.append(p.mesh, p.matrix) }
        if !glass {
            for i in m.v.indices where m.v[i].p.w == 22 { m.v[i].p.w = 3 }
        }
        return m
    }
}

// The same exhaust geometry is shared by the device renderer and the offline replay.
enum Afterfire {
    static func plumes(_ model: Model, nitro: Bool) -> Mesh {
        let m = Mesh()
        guard model != .volt else { return m }
        let jet = Surface(nitro ? 0x40b8ff : 0xff6a12, 0.44, 0, 1.3, 23)
        for side: Float in [-1, 1] {
            m.grid(18, 9, jet) { u, t in
                let r = 0.067 * (1.0 - t) * (1.0 + 0.38 * sin(t * Float.pi * 1.3))
                return V3(model.pipe * side + cos(u * tau) * r, 0.245 + sin(u * tau) * r, t)
            }
        }
        return m
    }
    static func pose(_ chassis: M4, _ model: Model, _ time: Float, _ boost: Int) -> M4 {
        var local = M4.pose(V3(0, 0, model.tail + 0.09))
        local.z *= 0.37 + 0.16 * sin(time * 73) + Float(boost) * 0.23
        return chassis * local
    }
}
