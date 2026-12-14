import SwiftUI

extension Color {
    static let lime = Color(red: 0.80, green: 1, blue: 0.23)
    static let horizon = Color(red: 0.16, green: 0.91, blue: 1)
    static let ink = Color(red: 0.055, green: 0.067, blue: 0.098)
}
struct CapsuleKey: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .bold, design: .rounded))
            .padding(.horizontal, 16).frame(minWidth: 46, minHeight: 44)
            .foregroundStyle(primary ? Color.black : Color.white)
            .background(primary ? Color.lime : Color.ink.opacity(0.84), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(primary ? 0 : 0.19)))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
    }
}
struct Share: UIViewControllerRepresentable {
    let image: UIImage
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [image], applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
struct Dashboard: View {
    @ObservedObject var session: Session
    @State private var offset = CGSize.zero
    private var r: Race { session.race }
    private var orbitPad: some View {
        Color.clear.contentShape(Rectangle()).gesture(
            DragGesture(minimumDistance: 1).onChanged { e in
                if let rig = session.renderer?.rig {
                    rig.orbit += Float(e.translation.width - offset.width) * 0.012
                    rig.lift = clamp(rig.lift - Float(e.translation.height - offset.height) * 0.017, 0.42, 5.6)
                }
                offset = e.translation
            }.onEnded { _ in offset = .zero })
    }
    private var shade: some View {
        LinearGradient(
            colors: [.black.opacity(0.74), .clear, .clear, .black.opacity(0.86)], startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false).ignoresSafeArea()
    }
    private var garage: some View {
        ZStack {
            orbitPad
            shade
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("ASPHALT").font(.system(size: 13, weight: .black)).tracking(6)
                        Text("HORIZON").font(.system(size: 30, weight: .black, design: .rounded)).italic()
                            .foregroundStyle(Color.lime)
                    }
                    Spacer()
                    Text("\(r.profile.credits)  CR").font(.headline.monospacedDigit())
                    Button {
                        session.sheet = .options
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
                Spacer()
                HStack(spacing: 11) {
                    Button {
                        session.choose(r.profile.model - 1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }.accessibilityLabel("Предыдущая машина")
                    VStack(alignment: .leading, spacing: 1) {
                        Text("DAIKOKU   /   0\(r.profile.model+1)   —   0\(Model.allCases.count)")
                            .font(.system(size: 10, weight: .heavy)).tracking(1.4).foregroundStyle(
                                Color.horizon)
                        Text(r.profile.car.title).font(.system(size: 22, weight: .heavy, design: .rounded))
                            .italic().lineLimit(1).minimumScaleFactor(0.7)
                    }.frame(width: 236, alignment: .leading)
                    Button {
                        session.choose(r.profile.model + 1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }.accessibilityLabel("Следующая машина")
                }
                HStack {
                    Button {
                        session.sheet = .setup
                    } label: {
                        Label("Тюнинг", systemImage: "wrench.adjustable")
                    }
                    Button {
                        session.sheet = .events
                    } label: {
                        Text(session.mode.name)
                        Image(systemName: "chevron.down")
                    }
                    Spacer()
                    Button {
                        session.launch()
                    } label: {
                        Label("СТАРТ", systemImage: "flag.checkered")
                    }.buttonStyle(CapsuleKey(primary: true))
                }
            }.padding(.horizontal, 14).padding(.vertical, 9)
        }
    }
    private var hud: some View {
        ZStack {
            TouchHUD(session: session)
            VStack {
                HStack(alignment: .top) {
                    GPS(race: r).allowsHitTesting(false)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(r.district.name).foregroundStyle(Color.lime)
                        switch r.mode {
                        case .roam: Text(r.wet > 0.67 ? "ЛИВЕНЬ" : (r.wet > 0.14 ? "МОРОСЬ" : "ЯСНО"))
                        case .drift: Text("\(Int(r.score)) / 1200   ·   \(Int(max(0,90-r.elapsed))) c")
                        case .elimination: Text("P\(r.rank)    ·    \(Int(max(0,r.nextCut-r.elapsed))) c")
                        default: Text("P\(r.rank) / 4    ·    \(Int(max(0,r.goal-r.progress))) м")
                        }
                        if r.draft { Text("СЛИПСТРИМ").foregroundStyle(Color.horizon) }
                        if r.contact.route != 0 && r.mode != .roam { Text("Вернитесь на маршрут") }
                    }.font(.system(size: 13, weight: .heavy, design: .rounded)).monospacedDigit().shadow(
                        radius: 2
                    )
                    .padding(9).background(.black.opacity(0.54), in: RoundedRectangle(cornerRadius: 13))
                    .allowsHitTesting(false)
                    Spacer()
                    Button {
                        session.change(.photo)
                    } label: {
                        Image(systemName: "camera.fill")
                    }
                    Button {
                        session.change(.pause)
                    } label: {
                        Image(systemName: "pause.fill")
                    }
                }
                Spacer()
                VStack(spacing: 1) {
                    if r.car.boost > 0 {
                        Text(["", "NITRO", "DOUBLE", "SHOCKWAVE"][r.car.boost]).font(.caption.bold())
                            .foregroundStyle(
                                r.car.boost == 3 ? Color(red: 0.87, green: 0.67, blue: 1) : Color.horizon
                            )
                            .shadow(color: r.car.boost == 3 ? Color.purple : Color.blue, radius: 6)
                            .scaleEffect(1 + CGFloat(r.car.shock) * 0.13)
                    }
                    HStack(alignment: .lastTextBaseline, spacing: 7) {
                        Text("\(Int(r.car.speed*3.6))").font(
                            .system(size: 42, weight: .black, design: .rounded)
                        ).italic().monospacedDigit()
                        VStack(alignment: .leading) {
                            Text(r.profile.car == .volt ? "EV" : "G\(r.car.gear)").font(.headline)
                                .foregroundStyle(Color.lime)
                            Text("КМ/Ч").font(.system(size: 10, weight: .black))
                        }
                    }
                    ProgressView(value: Double(r.car.rpm) / 9250).tint(
                        r.car.rpm > 8050 ? Color.red : Color.lime)
                    ProgressView(value: Double(r.car.charge)).tint(Color.horizon).padding(.top, 3)
                }.frame(width: 145).padding(.horizontal, 13).padding(.bottom, 9)
                    .background(.black.opacity(0.49), in: RoundedRectangle(cornerRadius: 16))
                    .allowsHitTesting(false)
            }.padding(9)
            if r.countdown > 0 {
                Text("\(Int(ceil(r.countdown)))").font(.system(size: 88, weight: .black, design: .rounded))
                    .italic().foregroundStyle(Color.lime).shadow(radius: 8).allowsHitTesting(false)
            }
        }
    }
    private var pause: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 16) {
                Text("ПАУЗА").font(.largeTitle.bold()).italic()
                HStack {
                    Button("Гараж") { session.change(.garage) }
                    Button("На трассу") {
                        r.resetToRoad()
                        session.change(.racing)
                    }
                    Button("Настройки") { session.sheet = .options }
                    Button("Продолжить") { session.change(.racing) }.buttonStyle(CapsuleKey(primary: true))
                }
                Text("Тормоз в повороте — дрифт. Удерживайте тормоз после остановки для заднего хода.")
                Text("Нажмите N₂O до трёх раз подряд для усиления.")
            }.font(.footnote.weight(.medium))
        }
    }
    private var photo: some View {
        ZStack {
            orbitPad
            VStack {
                HStack {
                    Button("Назад") { session.change(.racing) }
                    Spacer()
                    Button {
                        if let g = session.renderer?.rig { g.distance = min(17, g.distance + 1) }
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                    }
                    Button {
                        if let g = session.renderer?.rig { g.distance = max(3.2, g.distance - 1) }
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                    }
                    Button {
                        session.snap()
                    } label: {
                        Label("Снимок", systemImage: "camera.fill")
                    }.buttonStyle(CapsuleKey(primary: true))
                }
                Spacer()
            }.padding(10)
        }
    }
    private var result: some View {
        ZStack {
            shade
            VStack {
                Text(r.won ? "ПОБЕДА" : "ЗАЕЗД ЗАВЕРШЁН").font(.largeTitle.bold()).italic()
                Text("+\(r.reward) CR  •  \(r.elapsed, specifier:"%.2f") с").foregroundStyle(Color.lime).bold()
                Spacer()
                HStack {
                    Button("Гараж") { session.change(.garage) }
                    Button("Ещё раз") { session.launch() }.buttonStyle(CapsuleKey(primary: true))
                }
            }.padding()
        }
    }
    var body: some View {
        ZStack {
            EngineView(session: session).ignoresSafeArea()
            if let message = session.failure {
                Text(message).padding().background(.black)
            } else if session.loading {
                LoadingView(fraction: session.progress, stage: session.stage).zIndex(2).transition(.opacity)
            } else {
                switch r.screen {
                case .garage: garage
                case .racing: hud
                case .pause: pause
                case .photo: photo
                case .result: result
                }
            }
        }.buttonStyle(CapsuleKey()).foregroundStyle(.white)
            .sheet(item: $session.sheet) { panel in MenuPanel(session: session, panel: panel) }
            .sheet(item: $session.shot) { photo in Share(image: photo.image) }
    }
}
