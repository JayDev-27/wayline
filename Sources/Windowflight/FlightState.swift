import Combine
import Foundation
import QuartzCore

enum FlightView: String, CaseIterable, Identifiable, Codable {
    case windowSeat = "Window Seat"
    case openSky = "Open View"

    var id: Self { self }
    var symbol: String { self == .windowSeat ? "rectangle.portrait" : "sun.horizon" }
}

enum FlightLight: String, CaseIterable, Identifiable, Codable {
    case natural = "Natural"
    case blueHour = "Blue Hour"

    var id: Self { self }
}

enum DisplayTarget: String, CaseIterable, Identifiable {
    case all = "All Displays"
    case primary = "Main Display"
    var id: Self { self }
}

struct RenderSettings: Codable, Equatable {
    var theme: Theme = .alpine
    var journey: Journey { theme.journey }
    var view: FlightView = .windowSeat
    var light: FlightLight = .natural
    var speed = 1.0
    var reducedMotion = false
}

@MainActor
final class FlightState: ObservableObject {
    @Published private(set) var paused = false
    @Published private(set) var desktopActive: Bool
    @Published private(set) var fullFlight = false
    @Published var settings: RenderSettings {
        didSet { defaults.set(try? JSONEncoder().encode(settings), forKey: "renderSettings") }
    }
    @Published var lowPower: Bool {
        didSet { defaults.set(lowPower, forKey: "lowPower") }
    }
    @Published var displayTarget: DisplayTarget {
        didSet { defaults.set(displayTarget.rawValue, forKey: "displayTarget") }
    }

    private let defaults: UserDefaults
    private var suspended = false
    private var resumeTime: CFTimeInterval? = CACurrentMediaTime()
    private var elapsed: CFTimeInterval = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = defaults.data(forKey: "renderSettings")
            .flatMap { try? JSONDecoder().decode(RenderSettings.self, from: $0) } ?? RenderSettings()
        lowPower = defaults.bool(forKey: "lowPower")
        desktopActive = defaults.bool(forKey: "desktopActive")
        displayTarget = defaults.string(forKey: "displayTarget").flatMap(DisplayTarget.init(rawValue:)) ?? .all
    }

    func sample(at now: CFTimeInterval = CACurrentMediaTime()) -> FlightFrame {
        let time = elapsed + (resumeTime.map { max(0, now - $0) * settings.speed } ?? 0)
        if fullFlight && settings.journey == .plane { return FlightLeg.sample(time) }
        return .loop(settings.theme, time: time)
    }

    var finished: Bool { fullFlight && sample().leg == .arrival && sample().progress >= 1 }

    func select(_ theme: Theme) {
        guard theme != settings.theme else { return }
        settings.theme = theme
        fullFlight = false
        seek(to: 0)
    }

    func setSpeed(_ speed: Double) {
        let now = CACurrentMediaTime()
        commitElapsed(at: now)
        settings.speed = min(2, max(0.25, speed))
    }

    func setFullFlight(_ enabled: Bool) {
        if enabled { settings.theme = .alpine }
        fullFlight = enabled
        seek(to: 0)
        if paused { togglePause() }
    }

    func jump(to leg: FlightLeg) {
        settings.theme = .alpine
        fullFlight = true
        seek(to: leg.start)
    }

    func togglePause() {
        paused.toggle()
        updateClock()
    }

    func setDesktopActive(_ value: Bool) {
        desktopActive = value
        defaults.set(value, forKey: "desktopActive")
    }

    func setSuspended(_ value: Bool) {
        suspended = value
        updateClock()
    }

    private func seek(to time: Double) {
        elapsed = time
        if resumeTime != nil { resumeTime = CACurrentMediaTime() }
    }

    private func commitElapsed(at now: CFTimeInterval) {
        if let resumeTime { elapsed += (now - resumeTime) * settings.speed }
        if resumeTime != nil { resumeTime = now }
    }

    private func updateClock() {
        let now = CACurrentMediaTime()
        commitElapsed(at: now)
        resumeTime = paused || suspended ? nil : now
    }
}
