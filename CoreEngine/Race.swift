import Foundation

enum Mode: Int, CaseIterable {
    case roam, sprint, circuit, drift, elimination
    var name: String { ["Свободная езда", "Спринт", "Кольцо", "Дрифт", "Выбывание"][rawValue] }
    var objective: String {
        [
            "Без таймера · все районы", "Сюто → Сибуя · придите первым", "Один круг · 4 машины",
            "Наберите 1 200 очков за 90 с", "Последний выбывает каждые 30 с",
        ][rawValue]
    }
}
enum Screen { case garage, racing, pause, photo, result }
struct Driver {
    var id: Int, start: Float, travel: Float, speed: Float, lane: Float, target: Float, pace: Float
    var rival: Bool, alive = true
    var p = V3.zero, yaw: Float = 0, pitch: Float = 0
    var s: Float { start + travel }
    mutating func place(_ map: Tokyo) {
        let q = map.point(s)
        p = q.offset(lane)
        yaw = q.dir.yaw
        pitch = q.slope
    }
}
struct Mark { let pos: V3, yaw: Float, when: Float }
final class Race {
    let map = Tokyo(), car = CarPhysicsController()
    var profile: Profile
    private let persist: Bool
    var screen: Screen = .garage
    var mode: Mode = .roam
    var contact: Contact
    var drivers = [Driver](), marks = [Mark]()
    var time: Float = 0, elapsed: Float = 0, countdown: Float = 0, resultTime: Float = 0
    var start: Float = 0, goal: Float = 0, progress: Float = 0, score: Float = 0
    var clock: Float = 0.24, wet: Float = 0.38, day: Float = 0.82
    var weather = 0, light = 0
    var rank = 1, reward = 0, won = false, draft = false
    var nextCut: Float = 30
    private var lastD: Float = 0, markTime: Float = 0, acc: Float = 0
    private var checkpoint: Float = 120
    var district: District { contact.road.district }
    init(_ p: Profile = Profile(), persist: Bool = true) {
        self.persist = persist
        profile = p
        contact = map.nearest(.zero)
        garage()
    }
    func garage() {
        screen = .garage
        mode = .roam
        drivers.removeAll()
        marks.removeAll()
        // The eastern end of the parking area faces the grove.
        car.reset(map.point(map.total - 42))
        contact = map.nearest(car.position)
        countdown = 0
        acc = 0
    }
    func launch(_ m: Mode, zone: District = .shrine) {
        mode = m
        screen = .racing
        elapsed = 0
        score = 0
        acc = 0
        resultTime = 0
        markTime = 0
        start = map.starts[(m == .roam ? zone : (m == .sprint ? .motorway : .shrine)).rawValue] + 20
        if zone == .garage && m == .roam { start = map.total - 290 }
        goal = m == .sprint ? map.starts[2] + 410 - start : (m == .drift ? map.starts[1] - start : map.total)
        progress = 0
        rank = 1
        nextCut = 30
        checkpoint = 120
        lastD = start
        draft = false
        countdown = m == .roam ? 0 : 3
        car.reset(map.point(start), lane: m == .roam ? 0 : -2)
        contact = map.nearest(car.position)
        marks.removeAll()
        drivers.removeAll()
        if m != .roam && m != .drift {
            for i in 0..<3 {
                let lane: Float = i % 2 == 0 ? 2 : -2
                drivers.append(
                    Driver(
                        id: i, start: start, travel: Float(i * 6), speed: 0, lane: lane, target: lane,
                        pace: Float(47 + i * 3), rival: true))
            }
        }
        var seed = Seed(27)
        for i in 0..<80 {
            let at = i < 28 ? map.starts[1] + Float(i) * 42 : map.total * Float(i - 28) / 52
            if abs(wrap(at - start + map.total / 2, map.total) - map.total / 2) < 55 { continue }
            let lane: Float = [-4.5, 0, 4.5][i % 3]
            drivers.append(
                Driver(
                    id: i + 3, start: at, travel: 0, speed: 14, lane: lane, target: lane,
                    pace: seed.get(15, 27), rival: false))
        }
        for i in drivers.indices { drivers[i].place(map) }
    }
    func resetToRoad() {
        let q = mode == .roam ? contact.road : map.point(lastD)
        let old = car.charge
        car.reset(q)
        car.charge = old
        contact = map.nearest(car.position)
    }
    private func finish(_ win: Bool) {
        screen = .result
        won = win
        resultTime = 0
        reward = win ? 1500 : 250
        profile.credits += reward
        if win { profile.medals[mode.name, default: 0] += 1 }
        if persist { profile.save() }
    }
    func advance(_ dt: Float, _ input: Controls) {
        let frame = clamp(dt, 0, 0.1)
        if screen == .pause || screen == .photo { return }
        time += frame
        if screen == .result {
            resultTime += frame
            return
        }
        clock = wrap(clock + frame / 360, 1)
        day = light == 0 ? clamp(0.52 + sin((clock - 0.18) * tau) * 0.82) : [1, 0.44, 1, 0.32, 0.02][light]
        let target: Float = weather == 0 ? [0.39, 1, 0][Int(time / 55) % 3] : [0.4, 0, 0.39, 1][weather]
        wet += (target - wet) * min(1, frame * (weather == 0 ? 0.3 : 2))
        guard screen == .racing else { return }
        if countdown > 0 {
            countdown = max(0, countdown - frame)
            return
        }
        let step: Float = 1 / 120
        acc += frame
        while acc >= step && screen == .racing {
            acc -= step
            elapsed += step
            contact = car.step(step, input, world: map, profile: profile, wet: wet, draft: draft)
            if contact.route == 0 {
                let delta = wrap(contact.road.d - lastD + map.total / 2, map.total) - map.total / 2
                if abs(delta) < 45 || mode == .roam {
                    progress += delta
                    lastD = contact.road.d
                }
                if progress >= checkpoint { checkpoint += 120 }
            }
            if mode == .drift && district == .shrine && contact.distance < 7.6 && car.drift > 0.3 {
                score += step * car.drift * min(110, abs(dot(car.velocity, forward(car.yaw).right)) * 16)
            }
            if car.drift > 0.35 && elapsed >= markTime && !car.airborne {
                marks.append(Mark(pos: car.position.at(car.height + 0.026), yaw: car.yaw, when: elapsed))
                markTime = elapsed + 0.032
            }
            while let first = marks.first, first.when < elapsed - 4 { marks.removeFirst() }
            traffic(step)
            adjudicate()
        }
    }
    private func traffic(_ dt: Float) {
        draft = false
        let n = map.total
        for i in drivers.indices where drivers[i].alive {
            var a = drivers[i]
            let q = map.point(a.s)
            let bend = abs(angle(map.point(a.s + max(20, a.speed * 1.35)).dir.yaw - q.dir.yaw))
            var desired = a.pace / (1 + bend * (a.rival ? 1.75 : 1.05))
            if a.rival {
                desired *= 1 - 0.16 * wet
                if a.travel < progress - 65 { desired += 4 }
                // Score three corridors by their unobstructed forward distance.
                var best: Float = -100
                for lane: Float in [-4, 0, 4] {
                    var gap: Float = 46
                    for b in drivers where b.alive && b.id != a.id && abs(b.lane - lane) < 2.7 {
                        let dx = wrap(b.s - a.s + 6, n) - 6
                        if dx < gap { gap = dx }
                    }
                    if contact.route == 0 && abs(contact.lane - lane) < 2.7 {
                        gap = min(gap, wrap(contact.road.d - a.s + 6, n) - 6)
                    }
                    let value = gap - abs(lane - a.target) * 1.5
                    if value > best {
                        best = value
                        a.target = lane
                    }
                }
                if best < 10 { desired = min(desired, 16) }
            }
            a.lane += clamp(a.target - a.lane, -dt * 4, dt * 4)
            a.speed += clamp(desired - a.speed, -dt * 16, dt * (a.rival ? 8.5 : 3))
            a.travel += a.speed * dt
            a.place(map)
            let rel = a.p.xz - car.position
            if dot(rel, rel) < 1600 && abs(a.p.y - car.height) < 1.9 {
                let dir = forward(a.yaw), along = dot(rel, dir), across = dot(rel, dir.right)
                if along > 4 && along < 32 && abs(across) < 1.8 && dot(dir, forward(car.yaw)) > 0.85 {
                    draft = true
                }
                if abs(along) < 4.4 && abs(across) < 1.94 {
                    let side = 1.94 - abs(across), nose = 4.4 - abs(along)
                    let normal = side < nose ? dir.right * (across >= 0 ? -1 : 1) : dir * (along >= 0 ? -1 : 1)
                    car.position += normal * min(side, nose)
                    car.hit(normal, obstacle: dir * a.speed)
                    if a.rival { a.target = a.lane < 0 ? 4 : -4 }
                }
            }
            drivers[i] = a
        }
    }
    private func adjudicate() {
        if mode == .roam { return }
        if mode == .drift {
            if elapsed >= 90 || progress >= goal { finish(score >= 1200) }
            return
        }
        let opponents = drivers.indices.filter { drivers[$0].alive && drivers[$0].rival }
        rank = 1 + opponents.filter { drivers[$0].travel > progress }.count
        if mode == .elimination {
            if elapsed >= nextCut {
                if rank > opponents.count {
                    finish(false)
                    return
                }
                if let loser = opponents.min(by: { drivers[$0].travel < drivers[$1].travel }) {
                    drivers[loser].alive = false
                }
                nextCut += 30
                if opponents.count == 1 { finish(true) }
            }
        } else if progress >= goal && checkpoint > goal {
            finish(rank == 1)
        } else if !opponents.isEmpty && opponents.allSatisfy({ drivers[$0].travel >= goal }) {
            finish(false)
        }
    }
}
