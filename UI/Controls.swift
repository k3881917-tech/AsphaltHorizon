import SwiftUI
import UIKit

private struct PadLayout {
    let size: CGSize
    var y: CGFloat { size.height - 58 }
    var gas: CGPoint { CGPoint(x: size.width - 59, y: y) }
    var brake: CGPoint { CGPoint(x: size.width - 155, y: y) }
    var nitro: CGPoint { CGPoint(x: size.width - 72, y: y - 96) }
    var wheel: CGPoint { CGPoint(x: 92, y: y - 32) }
}
private final class MultiPad: UIView {
    weak var session: Session?
    private var contacts = [ObjectIdentifier: CGPoint]()
    init(_ game: Session) {
        super.init(frame: .zero)
        session = game
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }
    required init?(coder: NSCoder) { return nil }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches, true) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches, true) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches, false) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { update(touches, false) }
    private func update(_ points: Set<UITouch>, _ down: Bool) {
        guard let session else { return }
        for t in points { contacts[ObjectIdentifier(t)] = down ? t.location(in: self) : nil }
        let l = PadLayout(size: bounds.size)
        var input = Controls()
        for p in contacts.values {
            if session.preset == .motion {
                if p.x < bounds.midX { input.brake = 1 } else { input.nitro = true }
            } else if p.x < bounds.midX {
                if session.preset == .wheel {
                    input.steer = clamp(Float(p.x - l.wheel.x) / 65, -1, 1)
                } else {
                    input.steer = p.x < 98 ? -1 : 1
                }
            } else if p.y < l.y - 49 {
                input.nitro = true
            } else if p.x < bounds.maxX - 108 {
                input.brake = 1
            } else {
                input.gas = 1
            }
        }
        session.controls = input
    }
}
private struct PadInput: UIViewRepresentable {
    let session: Session
    func makeUIView(context: Context) -> MultiPad { MultiPad(session) }
    func updateUIView(_ uiView: MultiPad, context: Context) {}
}
struct TouchHUD: View {
    @ObservedObject var session: Session
    private func key(_ symbol: String, _ text: String, _ at: CGPoint, _ pressed: Bool, _ tint: Color = .white)
        -> some View
    {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 24, weight: .bold))
            if !text.isEmpty { Text(text).font(.system(size: 10, weight: .heavy)) }
        }.foregroundStyle(pressed ? Color.black : tint)
            .frame(width: 79, height: 79)
            .background(pressed ? tint : Color.black.opacity(0.39), in: Circle())
            .overlay(Circle().stroke(tint.opacity(0.67), lineWidth: 1.4))
            .scaleEffect(pressed ? 0.94 : 1)
            .position(at)
    }
    var body: some View {
        GeometryReader { geo in
            let l = PadLayout(size: geo.size)
            let input = session.controls
            ZStack {
                PadInput(session: session)
                Group {
                    if session.preset == .motion {
                        key("arrow.down", "ДРИФТ", CGPoint(x: 55, y: l.y), input.brake > 0)
                        key("bolt.fill", "N₂O", l.gas, input.nitro, .horizon)
                    } else {
                        if session.preset == .wheel {
                            Image(systemName: "steeringwheel").resizable().frame(width: 142, height: 142)
                                .foregroundStyle(.white.opacity(0.78)).background(
                                    .black.opacity(0.42), in: Circle()
                                )
                                .rotationEffect(.degrees(Double(session.race.car.steer) * 109))
                                .position(l.wheel)
                        } else {
                            key("chevron.left", "", CGPoint(x: 54, y: l.y), input.steer < 0)
                            key("chevron.right", "", CGPoint(x: 144, y: l.y), input.steer > 0)
                        }
                        key("arrow.up", "ГАЗ", l.gas, input.gas > 0, .lime)
                        key("arrow.down", "ДРИФТ", l.brake, input.brake > 0)
                        key("bolt.fill", "N₂O", l.nitro, input.nitro, .horizon)
                    }
                }.allowsHitTesting(false)
            }
        }
    }
}
struct GPS: View {
    let race: Race
    var body: some View {
        Canvas { context, size in
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            let focus = race.car.position, dir = forward(race.car.yaw)
            func point(_ p: V2) -> CGPoint {
                let d = p - focus
                return CGPoint(
                    x: mid.x + CGFloat(dot(d, dir.right)) * 0.31, y: mid.y - CGFloat(dot(d, dir)) * 0.31)
            }
            for route in race.map.routes {
                var path = Path()
                path.move(to: point(route[0].p))
                for i in stride(from: 1, to: route.count, by: 3) { path.addLine(to: point(route[i].p)) }
                context.stroke(path, with: .color(.white.opacity(0.55)), lineWidth: 4)
            }
            var guide = Path()
            let origin = race.mode == .roam ? race.contact.road.d : race.start + race.progress
            guide.move(to: point(race.map.point(origin).p))
            for i in 1...45 { guide.addLine(to: point(race.map.point(origin + Float(i) * 6).p)) }
            context.stroke(guide, with: .color(.horizon), lineWidth: 2.7)
            for d in race.drivers where d.rival && d.alive {
                let p = point(d.p.xz)
                context.fill(
                    Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(.orange))
            }
        }.frame(width: 123, height: 89).background(.black.opacity(0.58)).clipShape(
            RoundedRectangle(cornerRadius: 17)
        )
        .overlay(Image(systemName: "location.north.fill").foregroundStyle(Color.lime))
    }
}
