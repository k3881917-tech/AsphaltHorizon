import SwiftUI

struct MenuPanel: View {
    @ObservedObject var session: Session
    let panel: Session.Panel
    private var race: Race { session.race }
    private var title: String {
        switch panel {
        case .events: return "Заезды"
        case .setup: return "Дайкоку  /  Тюнинг"
        case .options: return "Настройки"
        }
    }
    private func change(_ update: (inout Tuning) -> Void) {
        update(&race.profile.tune)
        race.profile.save()
        session.objectWillChange.send()
    }
    private func upgrade(_ name: String, _ path: WritableKeyPath<Tuning, Int>) -> some View {
        let level = race.profile.tune[keyPath: path], cost = (level + 1) * 500
        return Button {
            if level < 3 && race.profile.credits >= cost {
                race.profile.credits -= cost
                change { $0[keyPath: path] += 1 }
            }
        } label: {
            HStack {
                Text(name)
                Spacer()
                Text("\(level)/3")
                Text(level >= 3 ? "MAX" : "＋ \(cost) CR").foregroundStyle(Color.lime)
            }
        }.disabled(level >= 3 || race.profile.credits < cost)
    }
    private var setup: some View {
        Group {
            Section("Автопарк   •   \(race.profile.credits) CR") {
                Picker(
                    "Машина",
                    selection: Binding(
                        get: { race.profile.model },
                        set: {
                            session.choose($0)
                        })
                ) {
                    ForEach(Model.allCases, id: \.rawValue) { m in Text(m.title).tag(m.rawValue) }
                }.pickerStyle(.menu)
                HStack {
                    Text("Кузов")
                    Spacer()
                    ForEach(Tuning.palette.indices, id: \.self) { i in
                        let c = rgb(i == 0 ? race.profile.car.stock : Tuning.palette[i])
                        Button {
                            change { $0.paint = i }
                        } label: {
                            Circle().fill(Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z)))
                                .frame(width: 30, height: 30)
                                .overlay(
                                    Circle().stroke(.white, lineWidth: race.profile.tune.paint == i ? 3 : 0))
                        }.buttonStyle(.plain)
                    }
                }
                Picker(
                    "Диски",
                    selection: Binding(get: { race.profile.tune.rims }, set: { v in change { $0.rims = v } })
                ) {
                    Text("Заводские").tag(0)
                    Text("Хром").tag(1)
                    Text("Графит").tag(2)
                }
                Toggle(
                    "Антикрыло",
                    isOn: Binding(get: { race.profile.tune.wing }, set: { v in change { $0.wing = v } }))
                Toggle(
                    "Аэропакет",
                    isOn: Binding(get: { race.profile.tune.aero }, set: { v in change { $0.aero = v } }))
                if race.profile.car != .vector {
                    Toggle(
                        race.profile.car == .comet ? "Ливрея №55" : "Спортивная отделка",
                        isOn: Binding(get: { race.profile.tune.decals }, set: { v in change { $0.decals = v } })
                    )
                }
            }
            Section("Улучшения • сохраняются для выбранной машины") {
                upgrade("Двигатель", \.engine)
                upgrade(race.profile.car == .volt ? "Инвертор" : "Турбина", \.turbo)
                upgrade("Подвеска", \.suspension)
                upgrade("Шины", \.tyres)
            }
        }
    }
    private var events: some View {
        Group {
            Section("Карьера • победы и кредиты сохраняются") {
                ForEach(Mode.allCases, id: \.rawValue) { m in
                    Button {
                        session.mode = m
                        session.objectWillChange.send()
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(m.name).bold()
                                Text(m.objective).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let wins = race.profile.medals[m.name] { Text("★ \(wins)") }
                            if m == session.mode {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.lime)
                            }
                        }
                    }
                }
            }
            if session.mode == .roam {
                Section("Район старта") {
                    ForEach(District.allCases, id: \.rawValue) { zone in
                        Button {
                            session.district = zone
                            session.objectWillChange.send()
                        } label: {
                            HStack {
                                Text(zone.name)
                                Spacer()
                                if zone == session.district { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
            }
        }
    }
    private var options: some View {
        Group {
            Section("Управление") {
                Picker(
                    "Пресет",
                    selection: Binding(
                        get: { session.preset.rawValue },
                        set: { session.setPreset(Preset(rawValue: $0) ?? .buttons) })
                ) {
                    ForEach(Preset.allCases, id: \.rawValue) { p in
                        Text(p.title).tag(p.rawValue).disabled(
                            p == .motion && !session.motion.isDeviceMotionAvailable)
                    }
                }.pickerStyle(.segmented)
                Text(
                    "Наклон включает автогаз. Слева тормоз, справа нитро. Геймпад использует левый стик, RT, LT и A / ×."
                ).font(.footnote)
            }
            Section("Изображение") {
                Toggle(
                    "Запрашивать до 120 Гц • пониженное разрешение",
                    isOn: Binding(
                        get: { session.fast },
                        set: {
                            session.fast = $0
                            session.tuneFrames()
                            session.objectWillChange.send()
                        }))
                Picker(
                    "Погода",
                    selection: Binding(
                        get: { race.weather },
                        set: {
                            race.weather = $0
                            session.objectWillChange.send()
                        })
                ) {
                    Text("Смена").tag(0)
                    Text("Ясно").tag(1)
                    Text("Морось").tag(2)
                    Text("Ливень").tag(3)
                }
                Picker(
                    "Время",
                    selection: Binding(
                        get: { race.light },
                        set: {
                            race.light = $0
                            session.objectWillChange.send()
                        })
                ) {
                    Text("Цикл").tag(0)
                    Text("Рассвет").tag(1)
                    Text("День").tag(2)
                    Text("Закат").tag(3)
                    Text("Ночь").tag(4)
                }
            }
            Section("Авторы 3D-ассетов") {
                Text(
                    "Car Concept © 2024 Darmstadt Graphics Group GmbH, Eric Chadwick. Геометрия упрощена, колёса и материалы заменены."
                ).font(.caption)
                Link(
                    "Khronos • Car Concept",
                    destination: URL(
                        string: "https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/CarConcept"
                    )!)
                Link(
                    "Лицензия CC BY 4.0",
                    destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                Text("Poly Haven • CC0 • Amal Kumar, Dimitrios Savva").font(.caption)
            }
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                switch panel {
                case .events: events
                case .options: options
                case .setup: setup
                }
            }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Готово") { session.sheet = nil } }
                }
        }.tint(Color.lime).preferredColorScheme(.dark)
    }
}
