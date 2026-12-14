import Foundation
func check(_ value: Bool, _ what: String) {
    if !value { fatalError(what) }
    print("✓", what)
}
check(MemoryLayout<Vertex>.stride == 64 && MemoryLayout<M4>.stride == 64, "Metal vertex/matrix ABI")
let map = Tokyo()
print("Loop", map.total, "starts", map.starts)
check(map.total > 6000 && map.routes.count == 6, "main loop and grid")
for route in map.routes {
    for q in route {
        precondition(map.nearest(q.p).distance < 0.03 && q.dir.x.isFinite)
    }
}
check(length(map.point(-0.1).p - map.point(0.1).p) < 0.21, "continuous seam")
func run(_ seconds: Float, _ controls: Controls, _ car: CarPhysicsController, _ wet: Float = 0) {
    for _ in 0..<Int(seconds * 120) {
        _ = car.step(1 / 120, controls, world: map, profile: Profile(), wet: wet, draft: false)
    }
}
let a = CarPhysicsController(), b = CarPhysicsController()
let throttle = Controls(gas: 1)
a.reset(map.point(5))
b.reset(map.point(5))
run(2, throttle, a)
run(2, throttle, b, 1)
print("2 s", a.speed, a.rpm, a.gear)
check(a.gear == 1 && a.rpm < 8460, "below shift threshold")
run(0.45, throttle, a)
run(0.45, throttle, b, 1)
print("dry/wet m/s", a.speed, b.speed, a.gear)
check(a.speed > b.speed && a.speed > 17 && a.gear > 1, "traction and automatic gears")
for _ in 1...3 {
    run(0.04, Controls(nitro: true), a)
    run(0.04, Controls(), a)
}
check(a.boost == 3 && a.charge < 0.9, "three boost edges")
check(a.shock > 0.8 && a.surge > 0.6 && a.surge <= 1, "nitro impulse and rise")
run(0.45, Controls(steer: 0.9, brake: 1), b)
check(b.drift > 0.6 && abs(b.roll) > 0.001, "drift and suspension")
run(4, Controls(), a)
check(a.boost == 0 && map.nearest(a.position).distance < 9, "boost timeout and barrier")
run(0.6, Controls(), a)
check(a.shock == 0 && a.surge == 0, "nitro decay")
var oldProfile = Profile()
oldProfile.model = 1
oldProfile.credits = 7450
oldProfile.setups = Array(oldProfile.setups.prefix(3))
oldProfile.tune.tyres = 2
let migrated = Profile.restore(try JSONEncoder().encode(oldProfile))
check(
    migrated.setups.count == 7 && migrated.car == .kaze && migrated.credits == 7450 && migrated.tune.tyres == 2,
    "three-car profile migration preserves credits and tuning")
var volt = Profile()
volt.model = Model.volt.rawValue
let electric = CarPhysicsController()
electric.reset(map.point(0))
for i in 0..<265 {
    _ = electric.step(
        1 / 120, Controls(gas: 1, nitro: i == 40), world: map, profile: volt, wet: 0, draft: false)
}
check(
    electric.gear == 1 && electric.flame == 0 && electric.speed > 24 && electric.boost == 1,
    "EV single ratio and exhaust suppression")
let race = Race(persist: false)
race.launch(.sprint)
for _ in 0..<181 { race.advance(1 / 60, throttle) }
check(race.car.speed < 1, "starting grid")
for _ in 0..<600 { race.advance(1 / 60, throttle) }
check(race.elapsed > 9 && race.progress > 5 && race.drivers[0].travel > 40, "AI and player advance")
race.screen = .pause
let pos = race.car.position
race.advance(0.1, throttle)
check(pos == race.car.position, "pause")
for model in Model.allCases {
    var old = Int.max
    for lod in 0...3 {
        let m = Assembly(model, Tuning(), lod).merged(glass: true)
        print(model.title, lod, m.v.count / 3, "triangles")
        precondition(
            m.v.count % 3 == 0 && m.v.count < old && m.v.allSatisfy { $0.n.x.isFinite && $0.p.z.isFinite })
        old = m.v.count
        if model != .vector {
            let id: Float = [14, 15, 0, 16, 18, 17, 15][model.rawValue]
            let lenses = m.v.filter { $0.p.w == id }
            let left = lenses.filter { $0.p.x < 0 }, right = lenses.filter { $0.p.x > 0 }
            precondition(!left.isEmpty && left.count == right.count)
            for (p, q) in zip(left, right) {
                precondition(abs(p.p.x + q.p.x) < 0.0001 && p.p.y == q.p.y && p.p.z == q.p.z)
                precondition(
                    p.p.z < model.front && p.mat.z >= 0 && p.mat.z <= 1 && p.mat.w >= 0 && p.mat.w <= 1)
            }
            precondition(m.v.contains { $0.p.w == 22 })
        }
        if lod == 0 && CommandLine.arguments.contains("--mesh") {
            try m.v.withUnsafeBytes {
                try Data($0).write(to: URL(fileURLWithPath: "/tmp/vehicle\(model.rawValue).bin"))
            }
        }
    }
}
check(
    Model.allCases.count == 7 && Profile().setups.count == 7,
    "seven cars, paired lamp UVs and cabin glass at four LODs")
check(Mesh.resource("barrier0") != nil && Mesh.resource("vector0") != nil, "model resources")
let studio = Studio.build()
check(
    studio.v.contains(where: { $0.p.w == 20 }) && studio.v.allSatisfy { $0.n.x.isFinite && $0.p.z.isFinite },
    "studio floor and finite geometry")
if CommandLine.arguments.contains("--mesh") {
    try studio.v.withUnsafeBytes { try Data($0).write(to: URL(fileURLWithPath: "/tmp/studio.bin")) }
}
let city = City(map)
var count = 0
let scene = Mesh()
for chunk in city.chunks {
    let m = city.build(chunk)
    precondition(!m.v.isEmpty && m.v.allSatisfy { $0.n.x.isFinite && $0.p.z.isFinite })
    count += m.v.count / 3
    if CommandLine.arguments.contains("--mesh") && length(chunk.center) < 244 { scene.append(m) }
}
if !scene.v.isEmpty {
    try scene.v.withUnsafeBytes { try Data($0).write(to: URL(fileURLWithPath: "/tmp/city.bin")) }
}
print(city.chunks.count, "chunks", count, "triangles")
check(MemoryLayout<Frame>.stride == 272, "Metal frame ABI")
let rig = Rig()
let (frame, reflection) = rig.frames(race, 2.1, 1 / 60)
let origin = race.car.position.at(race.car.height).point()
let clip = frame.vp * origin, reflected = reflection.vp * origin
check(
    clip.w > 0 && abs(clip.x / clip.w) < 0.2 && abs(clip.y / clip.w) < 1 && abs(clip.y - reflected.y) < 0.001,
    "camera and mirror projection")
let slow = Race(persist: false), fast = Race(persist: false)
slow.launch(.roam)
fast.launch(.roam)
for _ in 0..<90 { slow.advance(1 / 60, throttle) }
for _ in 0..<180 { fast.advance(1 / 120, throttle) }
check(length(slow.car.position - fast.car.position) < 0.03, "60/120 Hz consistency")
let jump = CarPhysicsController()
jump.reset(map.point(map.starts[2] + 97), lane: 5)
jump.velocity = forward(jump.yaw) * 24
run(0.95, Controls(), jump)
check(jump.airborne && jump.height > 2, "ramp takeoff")
run(2, Controls(), jump)
check(!jump.airborne, "landing")
for mode in [Mode.circuit, .sprint] {
    let run = Race(persist: false)
    run.launch(mode)
    run.countdown = 0
    run.drivers.removeAll { !$0.rival }
    // Sample all intermediate gates along the circuit at 5 m spacing, including the seam.
    var distance: Float = 0
    while distance < run.goal + 10 && run.screen == .racing {
        run.car.reset(run.map.point(run.start + distance))
        run.advance(1 / 120, Controls())
        distance += 5
    }
    check(
        run.screen == .result && run.won && run.profile.credits == 4000,
        mode.name + " / gates, finish and award")
}
race.launch(.elimination)
race.countdown = 0
for _ in 0..<310 { race.advance(0.1, Controls()) }
check(race.screen == .result && !race.won, "elimination timer")
race.launch(.drift)
race.countdown = 0
race.elapsed = 89.99
race.advance(0.1, Controls())
check(race.screen == .result && !race.won, "drift timeout")

// Trace the device camera, acceleration and shader uniforms without simulating the HUD.
let replay = Race(persist: false), chase = Rig()
replay.launch(.roam)
replay.drivers.removeAll()
replay.countdown = 0
replay.car.reset(map.point(map.total - 109), lane: -3.9)
replay.car.velocity = V2(0, -3)
replay.time = 18
replay.light = 3
replay.weather = 2
var bytes = Data(), maxBoost = 0, peak: Float = 0
for i in 0..<156 {
    let nitro = i == 17 || i == 34 || i == 50
    replay.advance(1 / 30, Controls(gas: i < 97 ? 1 : 0, brake: i >= 124 ? 0.62 : 0, nitro: nitro))
    let c = replay.car
    var (first, second) = chase.frames(replay, 16 / 9, 1 / 30)
    peak = max(peak, c.speed)
    maxBoost = max(maxBoost, c.boost)
    var chassis = M4.pose(c.position.at(c.height), c.yaw, c.pitch, c.roll)
    var on: Float = c.boost > 0 ? 1 : 0
    var jets = Afterfire.pose(chassis, .comet, replay.time, c.boost)
    withUnsafeBytes(of: &first) { bytes.append(contentsOf: $0) }
    withUnsafeBytes(of: &second) { bytes.append(contentsOf: $0) }
    withUnsafeBytes(of: &chassis) { bytes.append(contentsOf: $0) }
    withUnsafeBytes(of: &on) { bytes.append(contentsOf: $0) }
    withUnsafeBytes(of: &jets) { bytes.append(contentsOf: $0) }
    if i == 55 {
        check(first.fx.x > 0.92 && first.view.z > 0.52 && first.env.w > 0.64, "shockwave frame and camera FOV")
        replay.screen = .photo
        let photo = Rig().frames(replay, 16 / 9, 1 / 30).0
        check(photo.fx.x == 0 && photo.view.z == 0 && photo.fx.y == 1, "photo mode disables boost optics")
        replay.screen = .racing
    }
}
print("Peak", peak * 3.6, "km/h; end", replay.car.position, "surge", replay.car.surge)
check(
    maxBoost == 3 && peak > 55 && replay.car.surge < 0.03 && replay.car.impact == 0,
    "full boost run and recovery")
if CommandLine.arguments.contains("--mesh") {
    try bytes.write(to: URL(fileURLWithPath: "/tmp/replay.bin"))
    try Afterfire.plumes(.comet, nitro: true).v.withUnsafeBytes {
        try Data($0).write(to: URL(fileURLWithPath: "/tmp/flames.bin"))
    }
}
