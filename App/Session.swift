import SwiftUI
import MetalKit
import CoreMotion
import CoreHaptics
import GameController
import AVFoundation

final class Feedback {
    private var engine: CHHapticEngine?
    private var players = [Int: CHHapticPatternPlayer]()
    private let audio = AVAudioEngine(), voice = AVAudioPlayerNode(), pitch = AVAudioUnitVarispeed()
    private var ready = false
    func start() {
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            engine = try? CHHapticEngine()
            engine?.isAutoShutdownEnabled = true
            try? engine?.start()
        }
        guard !ready else {
            if !audio.isRunning { try? audio.start() }
            if audio.isRunning && !voice.isPlaying { voice.play() }
            return
        }
        let channel = AVAudioSession.sharedInstance()
        try? channel.setCategory(.ambient, options: [.mixWithOthers])
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1),
            let loop = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44100),
            let samples = loop.floatChannelData?[0]
        else { return }
        loop.frameLength = 44100
        var random = Seed(8)
        for i in 0..<44100 {
            let t = Float(i) / 44100 * tau
            let bass = 0.36 * sin(t * 80) + 0.25 * sin(t * 160)
            let overtone = 0.13 * sin(t * 320 + sin(t * 12)) + 0.12 * sin(t * 400)
            samples[i] = (bass + overtone + random.get(-0.085, 0.085)) * (0.78 + 0.2 * sin(t * 40))
        }
        audio.attach(voice)
        audio.attach(pitch)
        audio.connect(voice, to: pitch, format: format)
        audio.connect(pitch, to: audio.mainMixerNode, format: format)
        voice.volume = 0
        voice.scheduleBuffer(loop, at: nil, options: .loops, completionHandler: nil)
        do {
            try audio.start()
            voice.play()
        } catch { voice.volume = 0 }
        ready = true
    }
    func update(_ game: Race, _ gas: Float) {
        guard ready else { return }
        if game.profile.car == .volt {
            pitch.rate = clamp(1.37 + game.car.speed * 0.047, 1.37, 4.0)
            voice.volume = game.screen == .racing ? gas * 0.045 + game.car.surge * 0.055 : 0
            return
        }
        pitch.rate = clamp(game.car.rpm / 2800, 0.45, 3.8)
        voice.volume = game.screen == .racing ? 0.079 + gas * 0.16 + Float(game.car.boost) * 0.043 : 0
    }
    func mute() { if ready { voice.volume = 0 } }
    func pulse(_ type: Pulse) {
        guard let engine else { return }
        let strength: Float, sharp: Float, key: Int
        switch type {
        case .shift: (strength, sharp, key) = (0.44, 0.75, 0)
        case .kerb: (strength, sharp, key) = (0.23, 0.67, 1)
        case .boost: (strength, sharp, key) = (0.77, 0.4, 2)
        case .crash: (strength, sharp, key) = (1, 0.93, 3)
        }
        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    .init(parameterID: .hapticIntensity, value: strength),
                    .init(parameterID: .hapticSharpness, value: sharp),
                ], relativeTime: 0)
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            players[key] = try engine.makePlayer(with: pattern)
            try players[key]?.start(atTime: CHHapticTimeImmediate)
        } catch { players[key] = nil }
    }
}
enum Preset: Int, CaseIterable {
    case buttons, motion, wheel
    var title: String { ["Кнопки", "Наклон", "Руль"][rawValue] }
}
@MainActor final class Session: NSObject, ObservableObject, @preconcurrency MTKViewDelegate {
    let race = Race(Profile.load()), motion = CMMotionManager(), feedback = Feedback()
    weak var view: MTKView?
    var renderer: Renderer?
    var controls = Controls()
    var preset = Preset(rawValue: UserDefaults.standard.integer(forKey: "steering")) ?? .buttons
    var mode: Mode = .roam, district: District = .shrine
    var fast = UserDefaults.standard.bool(forKey: "fast")
    var tilt: Float = 0, padPause = false
    var last: Double = 0, updateAt: Double = 0
    var active = true
    @Published private(set) var loading = true
    @Published private(set) var progress: Double = 0
    @Published private(set) var stage = "Запуск Metal"
    @Published var failure: String?
    @Published var sheet: Panel?
    @Published var shot: Photo?
    enum Panel: String, Identifiable {
        case setup, events, options
        var id: String { rawValue }
    }
    struct Photo: Identifiable {
        let id = UUID()
        let image: UIImage
    }
    func attach(_ view: MTKView) {
        self.view = view
        view.isPaused = true
        Task { @MainActor [weak self, weak view] in
            guard let self, let view else { return }
            do {
                let ready = try await Renderer(view, self.race) { value, message in
                    self.progress = value
                    self.stage = message
                    // Let SwiftUI present each completed loading stage.
                    try? await Task.sleep(nanoseconds: 16_666_667)
                }
                guard self.view === view else { return }
                self.renderer = ready
                ready.firstFrame = { [weak self] success in
                    guard let self else { return }
                    guard success else {
                        self.failure = "Metal не смог отрисовать первый кадр"
                        return
                    }
                    self.progress = 1
                    self.stage = "Гараж готов"
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        withAnimation(.easeOut(duration: 0.32)) { self.loading = false }
                    }
                }
                self.tuneFrames()
                self.race.car.onPulse = { [weak self] pulse in self?.feedback.pulse(pulse) }
                view.delegate = self
                view.isPaused = !self.active
            } catch {
                self.failure = error.localizedDescription
            }
        }
    }
    func tuneFrames() {
        view?.preferredFramesPerSecond = fast ? min(120, UIScreen.main.maximumFramesPerSecond) : 60
        renderer?.resolution = fast ? 0.59 : 0.83
        UserDefaults.standard.set(fast, forKey: "fast")
    }
    func setPreset(_ p: Preset) {
        preset = p
        controls = Controls()
        tilt = 0
        UserDefaults.standard.set(p.rawValue, forKey: "steering")
        motion.stopDeviceMotionUpdates()
        if p == .motion && motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 1 / 100
            motion.startDeviceMotionUpdates()
        }
        objectWillChange.send()
    }
    func choose(_ index: Int) {
        let n = Model.allCases.count
        race.profile.model = (index + n) % n
        race.profile.save()
        objectWillChange.send()
    }
    func launch() {
        feedback.start()
        race.launch(mode, zone: district)
        setPreset(preset)
        sheet = nil
        last = 0
        objectWillChange.send()
    }
    func change(_ screen: Screen) {
        controls = Controls()
        if screen == .garage {
            motion.stopDeviceMotionUpdates()
            race.garage()
            renderer?.rig.reset()
        } else {
            race.screen = screen
            if screen == .photo { renderer?.rig.reset() }
        }
        if screen != .racing { feedback.mute() }
        last = 0
        objectWillChange.send()
    }
    func focus(_ enabled: Bool) {
        active = enabled
        if !enabled && race.screen == .racing { change(.pause) }
        if !enabled {
            controls = Controls()
            feedback.mute()
            motion.stopDeviceMotionUpdates()
        } else if race.screen != .garage {
            setPreset(preset)
        }
        view?.isPaused = !enabled
        last = 0
    }
    func snap() {
        renderer?.capture = { [weak self] img in self?.shot = Photo(image: img) }
    }
    func draw(in view: MTKView) {
        guard active, let renderer else { return }
        let now = CACurrentMediaTime(), dt = Float(last == 0 ? 1 / 60 : now - last)
        last = now
        var input = controls
        if preset == .motion, let gravity = motion.deviceMotion?.gravity {
            let sign: Float = view.window?.windowScene?.interfaceOrientation == .landscapeLeft ? 1 : -1
            tilt += (Float(gravity.y) * sign * 2.7 - tilt) * min(1, dt * 11)
            input.steer = clamp(tilt, -1, 1)
            input.gas = input.brake > 0 ? 0 : 1
        }
        if let pad = GCController.controllers().first?.extendedGamepad {
            let x = pad.leftThumbstick.xAxis.value
            if abs(x) > 0.09 { input.steer = x }
            if pad.rightTrigger.isPressed || pad.leftTrigger.isPressed {
                input.gas = pad.rightTrigger.value
                input.brake = pad.leftTrigger.value
            }
            input.nitro = input.nitro || pad.buttonA.isPressed
            if pad.buttonMenu.isPressed && !padPause {
                if race.screen == .racing { change(.pause) } else if race.screen == .pause { change(.racing) }
            }
            padPause = pad.buttonMenu.isPressed
        }
        race.advance(dt, input)
        feedback.update(race, input.gas)
        renderer.render(view, race, dt)
        if now >= updateAt && race.screen != .garage {
            updateAt = now + 1.0 / (fast ? 120.0 : 60.0)
            objectWillChange.send()
        }
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
}
struct EngineView: UIViewRepresentable {
    let session: Session
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        session.attach(v)
        return v
    }
    func updateUIView(_ uiView: MTKView, context: Context) {}
}
