import Foundation

enum District: Int, CaseIterable {
    case shrine, motorway, neon, bay, garage
    var name: String {
        ["Сакура • Тогэ", "Сюто • Ванган", "Сибуя • Синдзюку", "Токийский залив", "Дайкоку"][rawValue]
    }
}
struct RoadPoint {
    var p: V2
    var h: Float
    var d: Float
    var district: District
    var half: Float
    var junction = false
    var dir = V2(0, -1)
    var slope: Float = 0
    var center: V3 { p.at(h) }
    func offset(_ side: Float, _ y: Float = 0) -> V3 { (p + dir.right * side).at(h + y) }
}
struct Contact {
    var road: RoadPoint
    var lane: Float
    var distance: Float
    var route: Int
}
struct Cell: Hashable {
    let x: Int, y: Int
    init(_ p: V2) {
        x = Int(floor(p.x / 64))
        y = Int(floor(p.y / 64))
    }
    init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }
}
struct Segment {
    let row: Int, i: Int
}
final class Tokyo {
    private(set) var routes = [[RoadPoint]]()
    private(set) var starts = [Float]()
    private var grid = [Cell: [Segment]]()
    var total: Float { routes[0].last!.d }
    init() {
        // Main loop. x,z in metres. The repeated seam has the same tangent and elevation.
        let knots: [V2] = [
            .init(0, 0), .init(0, -155), .init(85, -300), .init(-85, -470), .init(-72, -590),
            .init(140, -655), .init(130, -790), .init(15, -885), .init(95, -1045), .init(400, -1120),
            .init(720, -1120), .init(1160, -1120), .init(1430, -1050), .init(1550, -900),
            .init(1550, -680), .init(1550, -360), .init(1550, -40), .init(1630, 180), .init(1800, 325),
            .init(1800, 620), .init(1680, 815), .init(1450, 900), .init(950, 900), .init(450, 900),
            .init(225, 865), .init(45, 715), .init(0, 500), .init(0, 260), .init(0, 110),
        ]
        let cuts = [0, 9, 13, 19, 25]
        var main = [RoadPoint]()
        for i in knots.indices {
            let n = knots.count
            let a = knots[(i + n - 1) % n], b = knots[i], c = knots[(i + 1) % n], d = knots[(i + 2) % n]
            let steps = Int(ceil(length(c - b) / 5))
            let section = cuts.lastIndex(where: { $0 <= i })!
            let zone = District(rawValue: section)!
            for j in 0..<steps {
                let t = Float(j) / Float(steps), t2 = t * t, t3 = t2 * t
                let base = b * (2 * t3 - 3 * t2 + 1) + c * (3 * t2 - 2 * t3)
                let p = base + ((c - a) * (t3 - 2 * t2 + t) + (d - b) * (t3 - t2)) * 0.5
                let s = Float(i) + t
                var h: Float = 0
                if s < 9 {
                    let u = clamp((s - 1) / 8)
                    h = 42 * pow(sin(.pi * u), 2)
                }
                if s >= 9 && s < 13 { h = 14 * pow(sin(.pi * (s - 9) / 4), 2) }
                if s > 20 && s < 25 { h = 15 * pow(sin(.pi * (s - 20) / 5), 2) }
                let half: Float = zone == .shrine ? 8.5 : 12 + 30 * clamp(min(s - 25, 28 - s))
                main.append(RoadPoint(p: p, h: h, d: 0, district: zone, half: half))
            }
        }
        main.append(main[0])
        // At-grade street grid. Open up the guard rails on all participating roads.
        let crossroads: [V2] = [
            .init(1550, -680), .init(1550, -360), .init(1550, -40),
            .init(1180, -680), .init(1180, -360), .init(1180, -40),
            .init(1920, -680), .init(1920, -360), .init(1920, -40),
        ]
        var raw = [main]
        for (i, j) in [(3, 6), (4, 7), (5, 8), (3, 5), (6, 8)] {
            let a = crossroads[i], b = crossroads[j], count = Int(length(b - a) / 5)
            raw.append(
                (0...count).map { k in
                    RoadPoint(p: a + (b - a) * (Float(k) / Float(count)), h: 0, d: 0, district: .neon, half: 10)
                })
        }
        for r in raw.indices {
            var line = raw[r]
            for i in line.indices {
                let last = line.count - 1
                let a = line[i == 0 && r == 0 ? last - 1 : max(i - 1, 0)]
                let b = line[i == last && r == 0 ? 1 : min(i + 1, last)]
                line[i].dir = unit(b.p - a.p)
                line[i].slope = atan2(b.h - a.h, length(b.p - a.p))
                if i > 0 {
                    let dist = line[i - 1].d + length(line[i].p - line[i - 1].p)
                    line[i].d = dist
                }
                let p = line[i].p
                line[i].junction = crossroads.contains { length(p - $0) < 24 }
                if i < last { grid[Cell(p), default: []].append(Segment(row: r, i: i)) }
            }
            routes.append(line)
        }
        starts = District.allCases.map { district in routes[0].first { $0.district == district }!.d }
    }
    func point(_ s: Float) -> RoadPoint {
        let d = wrap(s, total), line = routes[0]
        var a = 0, b = line.count - 1
        while b - a > 1 {
            let m = (a + b) / 2
            if line[m].d <= d { a = m } else { b = m }
        }
        return interpolate(line[a], line[b], d)
    }
    private func interpolate(_ a: RoadPoint, _ b: RoadPoint, _ d: Float) -> RoadPoint {
        let w = clamp((d - a.d) / max(0.001, b.d - a.d))
        var f = a
        f.p += (b.p - a.p) * w
        f.d = d
        f.h = mix(a.h, b.h, w)
        f.dir = unit(a.dir + (b.dir - a.dir) * w)
        f.half = mix(a.half, b.half, w)
        f.slope = mix(a.slope, b.slope, w)
        return f
    }
    func nearest(_ p: V2) -> Contact {
        let cell = Cell(p)
        var best: Contact?
        func visit(_ seg: Segment) {
            let line = routes[seg.row], a = line[seg.i], b = line[seg.i + 1]
            let v = b.p - a.p, w = clamp(dot(p - a.p, v) / max(0.0001, dot(v, v)))
            let delta = p - (a.p + v * w), dist = length(delta)
            if let best, best.distance <= dist { return }
            let q = interpolate(a, b, mix(a.d, b.d, w))
            best = Contact(road: q, lane: dot(delta, q.dir.right), distance: dist, route: seg.row)
        }
        for x in cell.x - 1...cell.x + 1 {
            for y in cell.y - 1...cell.y + 1 {
                if let list = grid[Cell(x, y)] { for seg in list { visit(seg) } }
            }
        }
        if best == nil { for list in grid.values { for seg in list { visit(seg) } } }
        return best!
    }
    func ramp(_ c: Contact) -> Float {
        let d = c.road.d - starts[2]
        guard c.route == 0 && abs(c.lane - 5) < 2.6 && d > 100 && d < 116 else { return 0 }
        return (d - 100) * 0.16
    }
}
