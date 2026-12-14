import Foundation

struct Controls {
    var steer: Float = 0, gas: Float = 0, brake: Float = 0
    var nitro = false
}
enum Pulse { case shift, boost, crash, kerb }
struct Tuning: Codable, Equatable {
    var engine = 0, turbo = 0, suspension = 0, tyres = 0
    var paint = 0, rims = 0, wing = true, aero = true, decals = true
    static let palette = [0xff521d, 0x68ddff, 0xffd633, 0xeaecf3, 0xce1646, 0x4535a7]
}
enum Model: Int, CaseIterable {
    case comet, kaze, vector, volt, corsa, pickup, rotary
    var title: String {
        [
            "787B • 55", "SKYLINE R34", "VECTOR X", "MODEL S • PLAID", "F40 • COMPETIZIONE", "DRIFT PICKUP",
            "RX-7 • FD3S",
        ][rawValue]
    }
    var mass: Float { [930, 1380, 1230, 2162, 1130, 1900, 1260][rawValue] }
    var torque: Float { [565, 630, 805, 1280, 655, 840, 510][rawValue] }
    var wheel: Float { [0.351, 0.345, 0.385, 0.361, 0.341, 0.409, 0.342][rawValue] }
    var front: Float { [-1.39, -1.34, -1.49, -1.48, -1.28, -1.69, -1.26][rawValue] }
    var rear: Float { [1.36, 1.33, 1.31, 1.47, 1.25, 1.64, 1.235][rawValue] }
    var track: Float { [0.846, 0.827, 0.98, 0.833, 0.847, 0.94, 0.819][rawValue] }
    var stock: Int { [0xf8430c, 0x522058, 0x428afa, 0xe6eaf1, 0xda1022, 0x424447, 0x184699][rawValue] }
    var tail: Float { [2.22, 2.29, 1.94, 2.42, 2.18, 2.78, 2.19][rawValue] }
    var nose: Float { [-2.42, -2.27, -2.41, -2.5, -2.24, -2.71, -2.19][rawValue] }
    var beam: Float { [1.026, 0.992, 1.13, 0.997, 1.018, 1.125, 0.981][rawValue] }
    var pipe: Float { [0.51, 0.65, 0.60, 0, 0.158, 0.84, 0.61][rawValue] }
    var focus: Float { self == .pickup ? 0.94 : (self == .comet ? 0.55 : 0.68) }
}
struct Profile: Codable {
    var credits = 2500, model = 0, medals = [String: Int](), setups = Model.allCases.map { _ in Tuning() }
    var car: Model { Model(rawValue: model) ?? .comet }
    var tune: Tuning {
        get { setups[model] }
        set { setups[model] = newValue }
    }
    static let key = "horizon.profile.1"
    static func load() -> Profile {
        guard let data = UserDefaults.standard.data(forKey: key) else { return Profile() }
        return restore(data)
    }
    static func restore(_ data: Data) -> Profile {
        if var p = try? JSONDecoder().decode(Self.self, from: data),
            p.setups.count <= Model.allCases.count, p.setups.indices.contains(p.model)
        {
            while p.setups.count < Model.allCases.count { p.setups.append(Tuning()) }
            return p
        }
        return Profile()
    }
    func save() {
        if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.key) }
    }
}
final class CarPhysicsController {
    private static let ratios: [Float] = [3.18, 2.24, 1.66, 1.31, 1.06, 0.87, 0.74]
    var position = V2.zero, velocity = V2.zero
    var yaw: Float = 0, height: Float = 0, roll: Float = 0, pitch: Float = 0
    var steer: Float = 0, rpm: Float = 1150, charge: Float = 1, drift: Float = 0, spin: Float = 0
    var flame: Float = 0, shake: Float = 0, impact: Float = 0
    private(set) var surge: Float = 0, shock: Float = 0
    var gear = 1, boost = 0, airborne = false
    var onPulse: ((Pulse) -> Void)?
    var speed: Float { length(velocity) }
    private var vertical: Float = 0, yawRate: Float = 0, shift: Float = 0, cool: Float = 0, braking: Float = 0
    private var pressed = false, boostTime: Float = 0, kerbTime: Float = 0
    func reset(_ q: RoadPoint, lane: Float = 0) {
        position = q.offset(lane).xz
        height = q.h
        yaw = q.dir.yaw
        velocity = .zero
        roll = 0
        pitch = q.slope
        steer = 0
        rpm = 1150
        gear = 1
        boost = 0
        charge = 1
        drift = 0
        spin = 0
        flame = 0
        shake = 0
        impact = 0
        vertical = 0
        yawRate = 0
        shift = 0
        cool = 0
        braking = 0
        pressed = false
        boostTime = 0
        surge = 0; shock = 0
        kerbTime = 0
        airborne = false
    }
    func hit(_ normal: V2, obstacle: V2 = .zero) {
        let v = dot(velocity - obstacle, normal)
        if v < 0 { velocity -= normal * (1.2 * v) }
        if cool <= 0 {
            velocity *= 0.78
            shake = 0.8
            impact = 0.32
            onPulse?(.crash)
            cool = 0.45
        }
    }
    // Fixed 120 Hz. Velocity is in world space so the body may rotate independently in a slide.
    func step(_ dt: Float, _ input: Controls, world: Tokyo, profile: Profile, wet: Float, draft: Bool)
        -> Contact
    {
        let car = profile.car, tune = profile.tune, pre = world.nearest(position)
        let f = forward(yaw), speed0 = dot(velocity, f), lateral = dot(velocity, f.right)
        let gas = clamp(input.gas), brake = clamp(input.brake)
        let grip = (1 - 0.31 * wet) * (1 + 0.07 * Float(tune.tyres))
        cool -= dt
        shift -= dt
        kerbTime -= dt
        impact = max(0, impact - dt)
        shake = max(0, shake - 3 * dt)
        flame = max(0, flame - dt)
        if input.nitro && !pressed && charge >= 0.1 && boost < 3 {
            boost += 1
            boostTime = 2.8
            shock = 1
            charge -= 0.045
            onPulse?(.boost)
            shake = Float(boost) * 0.18
        }
        pressed = input.nitro
        if boost > 0 {
            charge = max(0, charge - dt * (0.095 + 0.048 * Float(boost)))
            boostTime -= dt
            if charge == 0 || boostTime <= 0 { boost = 0 }
        } else {
            charge = min(1, charge + dt * (0.019 + drift * 0.15 + (draft ? 0.09 : 0)))
        }
        // Separate rising edge and decay prevent an abrupt FOV snap at cutoff.
        shock = max(0, shock - dt * 1.72)
        surge += (Float(boost) / 3 - surge) * min(1, dt * (boost > 0 ? 14 : 5.6))
        if surge < 0.001 && boost == 0 { surge = 0 }
        steer += ((clamp(input.steer, -1, 1)) - steer) * min(1, dt * 9)
        let slideTarget: Float = brake > 0.25 && abs(steer) > 0.21 && speed0 > 9 ? 1 : 0
        drift += (slideTarget - drift) * dt * (slideTarget > 0 ? 6 : 2.6)
        let gearRatio = Self.ratios[gear - 1] * 3.54
        rpm = clamp(abs(speed0) * gearRatio * 60 / (tau * car.wheel), 1150 + gas * 1750, 9250)
        if car == .volt {
            rpm = clamp(speed * 81, 600, 9250)
        } else if shift <= 0 {
            let old = gear
            if rpm > 8460 && gear < Self.ratios.count { gear += 1 } else if rpm < 4580 && gear > 1 { gear -= 1 }
            if gear != old {
                shift = 0.18
                flame = 0.135
                onPulse?(.shift)
            }
        }
        let torque = car.torque * (1 - 0.38 * pow((rpm - 6500) / 6100, 2)) * (1 + 0.09 * Float(tune.engine))
        let turbo = 1 + Float(tune.turbo) * 0.09 * clamp((rpm - 2750) / 3100)
        let ratio: Float = car == .volt ? 9.5 : gearRatio
        let tractionMotor = car.torque * (1 + 0.08 * Float(tune.engine)) * min(1, 44 / max(speed, 1))
        let thrust = (car == .volt ? tractionMotor : torque) * turbo * ratio * 0.89 / (car.mass * car.wheel)
        let traction = grip * (13.6 + 0.0014 * speed * speed)
        var acc = min(traction, thrust) * gas * (shift > 0.09 ? 0.4 : 1)
        if boost > 0 {
            acc += Float(boost) * 5.5
            flame = car == .volt ? 0 : 0.07
        }
        if brake > 0.3 && speed0 < 1 && gas < 0.1 { braking += dt } else { braking = 0 }
        if braking > 0.35 {
            acc = speed0 > -11 ? -6 : 0
        } else if speed0 > 0 {
            acc -= min(speed0 / dt, brake * 16 * grip * (1 - 0.75 * drift))
        }
        let drag: Float = (draft ? 0.00036 : 0.00054)
        acc -= drag * speed0 * abs(speed0) + clamp(speed0 * 5, -1, 1) * 0.45
        acc -= 9.81 * sin(pre.road.slope) * dot(f, pre.road.dir)
        let limit = (0.24 + grip * 0.75 + 0.035 * Float(tune.suspension)) / (1 + speed * 0.016)
        let turn = steer * min(limit, abs(speed0) * 0.21) * (1 + drift * 1.1) * (speed0 < 0 ? -1 : 1)
        yawRate += (turn - yawRate) * dt * 8
        if !airborne {
            yaw = angle(yaw + yawRate * dt)
            let damping = grip * mix(7.7, 1.55, drift)
            velocity += f * (acc * dt) - f.right * (lateral * min(1, damping * dt))
        }
        position += velocity * dt
        var c = world.nearest(position)
        let edge = c.road.half - max(1.08, car.beam)
        if c.distance > edge {
            let n = unit(c.road.p - position)
            position += n * (c.distance - edge)
            hit(n)
            c = world.nearest(position)
        } else if c.distance > edge - 0.7 && speed > 6 && kerbTime <= 0 {
            onPulse?(.kerb)
            kerbTime = 0.18
            shake = max(shake, 0.12)
        }
        let ground = c.road.h + world.ramp(c)
        let rise = ground - height
        if !airborne && world.ramp(pre) > 2 && rise < -1 {
            airborne = true
            vertical = max(2, speed * 0.16)
        }
        if airborne {
            vertical -= 14 * dt
            height += vertical * dt
            if height <= ground {
                height = ground
                airborne = false
                shake = 0.43
                onPulse?(.kerb)
            }
        } else {
            height = ground
        }
        let suspension = 1 / (1 + 0.15 * Float(tune.suspension))
        let slope = c.road.slope * dot(f, c.road.dir)
        let target: Float =
            airborne ? vertical * 0.014 : slope + acc * 0.002 * suspension + (world.ramp(c) > 0 ? 0.15 : 0)
        pitch += (target - pitch) * dt * 11
        roll += (clamp(yawRate * speed * 0.003, -0.09, 0.09) * suspension - roll) * dt * 9
        spin = wrap(spin - speed0 * dt / car.wheel, tau)
        return c
    }
}
