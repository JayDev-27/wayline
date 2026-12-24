import AppKit
import AVFoundation

@main
struct EngineChecks {
    @MainActor
    static func main() async throws {
        let checks = EngineChecks()
        try checks.testFlightPhasesAndTransitions()
        let resources = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try checks.testEveryThemeRendersAndMoves(resources: resources)
        try checks.testRoadsideSceneChangesAreContinuous(resources: resources)
        try await checks.testAerialExportAndRegisterInIsolatedGallery(resources: resources)
        print("Checked all 18 themes, road and rail loops, six flight phases and the HEVC Aerial pipeline.")
    }
    func testFlightPhasesAndTransitions() throws {
        for leg in FlightLeg.allCases {
            let first = FlightLeg.sample(leg.start)
            try equal(first.leg, leg)
            try equal(first.blend, 0)
            try equal(first.progress, 0)
            let nearEnd = FlightLeg.sample(leg.start + leg.duration - 0.001)
            try greater(nearEnd.progress, 0.99)
            if leg != .arrival { try greater(nearEnd.blend, 0.99) }
        }
        try equal(FlightLeg.sample(FlightLeg.end + 10).progress, 1)
    }

    @MainActor
    func testRoadsideSceneChangesAreContinuous(resources: URL) throws {
        let renderer = try FlightRenderer(resources: resources)
        for theme in Theme.allCases {
            guard let loop = theme.motionLoop else { continue }
            var settings = RenderSettings(theme: theme)
            settings.light = .blueHour
            let start = try data(renderer, theme, time: 0, settings: settings)
            let repeated = try data(renderer, theme, time: loop, settings: settings)
            try check(meanPixelChange(start, repeated) < 0.12, "Loop does not close in \(theme.title)")
            guard theme.roadside != nil else { continue }
            for transition in [21.0, 45.0] {
                let before = try data(renderer, theme, time: transition - 0.001, settings: settings)
                let after = try data(renderer, theme, time: transition + 0.001, settings: settings)
                let change = meanPixelChange(before, after)
                try check(change < 0.8, "Visible cut in \(theme.title) at \(transition) seconds (\(change))")
            }
        }
    }

    @MainActor
    func testEveryThemeRendersAndMoves(resources: URL) throws {
        let renderer = try FlightRenderer(resources: resources)
        for theme in Theme.allCases {
            var settings = RenderSettings(theme: theme)
            let first = try data(renderer, theme, time: 5, settings: settings)
            let second = try data(renderer, theme, time: 13, settings: settings)
            try different(first, second, theme.title)
            settings.view = .openSky
            let withoutFrame = try data(renderer, theme, time: 5, settings: settings)
            try different(first, withoutFrame, theme.title)
        }
        for leg in FlightLeg.allCases {
            let frame = FlightLeg.sample(leg.start + leg.duration - 2)
            let result = try renderer.previewImage(frame: frame, settings: RenderSettings(),
                                                  size: CGSize(width: 640, height: 360))
            try equal(result.width, 640)
        }
    }

    @MainActor
    func testAerialExportAndRegisterInIsolatedGallery(resources: URL) async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let manifestFolder = root.appendingPathComponent("manifest", isDirectory: true)
        try fm.createDirectory(at: manifestFolder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let manifest = manifestFolder.appendingPathComponent("entries.json")
        let original = Data(#"{"assets":[{"id":"unrelated-existing-entry","anything":"preserve"}],"categories":[],"version":99}"#.utf8)
        try original.write(to: manifest)
        let movie = root.appendingPathComponent("flight.mov")
        let poster = root.appendingPathComponent("poster.jpg")
        let renderer = try FlightRenderer(resources: resources)
        let settings = RenderSettings(theme: .alpine)
        try await AerialMovie.write(output: movie, poster: poster, settings: settings, renderer: renderer,
                                    width: 640, height: 360, seconds: 2) { _ in }
        let av = AVURLAsset(url: movie)
        let tracks = try await av.loadTracks(withMediaType: .video)
        let track = try require(tracks.first)
        let formatDescriptions = try await track.load(.formatDescriptions)
        let format = try require(formatDescriptions.first)
        try equal(CMFormatDescriptionGetMediaSubType(format), kCMVideoCodecType_HEVC)
        let duration = try await av.load(.duration)
        try check(abs(duration.seconds - 2) < 0.03, "Aerial duration")
        try check(fm.fileExists(atPath: poster.path), "Aerial poster")

        let catalog = AerialCatalog(base: root)
        try check(try !catalog.contains(settings), "Aerial is absent before registering")
        try catalog.register(movie: movie, poster: poster, title: catalog.title(for: settings), settings: settings)
        try check(try catalog.contains(settings), "Aerial is present after registering")
        let edited = try require(JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? [String: Any])
        try equal(edited["version"] as? Int, 99)
        let assets = try require(edited["assets"] as? [[String: Any]])
        try equal(assets.count, 2)
        try equal(assets.last?["anything"] as? String, "preserve")
        try equal(try Data(contentsOf: manifest.appendingPathExtension("windowflight-backup")), original)

        let oldBrand = String(decoding: try Data(contentsOf: manifest), as: UTF8.self)
            .replacingOccurrences(of: "Wayline", with: "Windowflight")
        try Data(oldBrand.utf8).write(to: manifest)
        try catalog.updateDisplayNames()
        let renamed = try require(JSONSerialization.jsonObject(with: Data(contentsOf: manifest)) as? [String: Any])
        let renamedAssets = try require(renamed["assets"] as? [[String: Any]])
        try equal(renamedAssets.first?["id"] as? String, assets.first?["id"] as? String)
        try equal(renamedAssets.first?["localizedNameKey"] as? String, "Wayline · Alpine Passage")
        try equal(renamedAssets.last?["anything"] as? String, "preserve")
    }

    @MainActor
    private func data(_ renderer: FlightRenderer, _ theme: Theme, time: Double, settings: RenderSettings) throws -> Data {
        let image = try renderer.previewImage(frame: .loop(theme, time: time), settings: settings,
                                               size: CGSize(width: 384, height: 216))
        let data = try require(image.dataProvider?.data)
        return data as Data
    }
}

private struct VerificationFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private func check(_ value: Bool, _ message: String) throws {
    if !value { throw VerificationFailure(message: message) }
}

private func equal<T: Equatable>(_ actual: T, _ expected: T) throws {
    try check(actual == expected, "Expected \(expected), got \(actual)")
}

private func greater<T: Comparable>(_ actual: T, _ expected: T) throws {
    try check(actual > expected, "Expected \(actual) to be greater than \(expected)")
}

private func different<T: Equatable>(_ first: T, _ second: T, _ theme: String) throws {
    try check(first != second, "Expected changed pixels for \(theme)")
}

private func meanPixelChange(_ first: Data, _ second: Data) -> Double {
    let sum = zip(first, second).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
    return Double(sum) / Double(first.count)
}

private func require<T>(_ value: T?) throws -> T {
    guard let value else { throw VerificationFailure(message: "Required verification output missing") }
    return value
}
