import AppKit
import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import VideoToolbox

@MainActor
final class LockScreen: ObservableObject {
    @Published private(set) var progress: Double?
    @Published private(set) var message: String?
    @Published private(set) var galleryPrepared = false
    let available = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26

    private var job: Task<Void, Never>?
    private let catalog = AerialCatalog()

    init() { galleryPrepared = catalog.galleryUsesLocalManifest }

    func prepare(settings: RenderSettings, renderer: FlightRenderer) {
        guard available, job == nil else { return }
        message = nil
        progress = 0
        job = Task { [weak self] in
            guard let self else { return }
            defer { self.progress = nil; self.job = nil }
            do {
                try catalog.updateDisplayNames()
                let title = catalog.title(for: settings)
                if try catalog.contains(settings) {
                    try await showInWallpaperGallery(title)
                    return
                }
                let directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
                defer { try? FileManager.default.removeItem(at: directory) }
                let output = directory.appendingPathComponent("Wallpaper.mov")
                let still = directory.appendingPathComponent("Poster.jpg")
                try await AerialMovie.write(output: output, poster: still, settings: settings,
                                           renderer: renderer) { self.progress = $0 }
                try Task.checkCancellation()
                try catalog.register(movie: output, poster: still, title: title, settings: settings)
                try await showInWallpaperGallery(title)
            } catch is CancellationError {
                message = "Preparation cancelled."
            } catch {
                message = error.localizedDescription
            }
        }
    }

    func cancel() { job?.cancel() }

    func restoreGallery() {
        guard job == nil else { return }
        do {
            try catalog.restoreSystemGallery()
            galleryPrepared = false
            message = "Restored the system Aerial gallery."
            job = Task { [weak self] in
                guard let self else { return }
                await self.refreshWallpaperGallery()
                self.job = nil
            }
        } catch {
            message = error.localizedDescription
        }
    }

    private func showInWallpaperGallery(_ title: String) async throws {
        try catalog.useLocalManifestInGallery()
        galleryPrepared = true
        await refreshWallpaperGallery()
        message = "Under Wayline in Wallpaper settings, select \(title) as the wallpaper. Turn on Show as Screen Saver if you want it there as well."
        openSettings()
    }

    private func refreshWallpaperGallery() async {
        await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            process.arguments = ["-u", NSUserName(), "WallpaperAerialsExtension", "WallpaperAgent"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
            if process.isRunning { process.waitUntilExit() }
        }.value
    }

    func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}

@MainActor
enum AerialMovie {
    static func write(output: URL, poster: URL, settings: RenderSettings, renderer: FlightRenderer,
                      width: Int = 1920, height: Int = 1080, seconds: Int = 24,
                      progress: (Double) -> Void) async throws {
        let fps: Int32 = 30
        let writer = try AVAssetWriter(outputURL: output, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
            ],
            AVVideoCompressionPropertiesKey: [
                AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel as String,
                AVVideoAverageBitRateKey: 7_000_000,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: 30
            ]
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferMetalCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:]
            ])
        guard writer.canAdd(input) else { throw LockScreenError.encoder }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? LockScreenError.encoder }
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool else {
            writer.cancelWriting()
            throw LockScreenError.encoder
        }

        do {
            let loop = settings.theme.motionLoop
            let motion = settings.reducedMotion ? 0.18 : 1.0
            let travelRate = max(0.25, settings.speed) * motion
            let duration = loop.map { min(96, $0 / travelRate) } ?? Double(seconds)
            let frameCount = Int(duration * Double(fps))
            for index in 0..<frameCount {
                try Task.checkCancellation()
                let deadline = CACurrentMediaTime() + 8
                while !input.isReadyForMoreMediaData {
                    guard writer.status == .writing, CACurrentMediaTime() < deadline else {
                        throw writer.error ?? LockScreenError.encoder
                    }
                    try await Task.sleep(for: .milliseconds(10))
                }
                var pixelBuffer: CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer) == kCVReturnSuccess,
                      let pixelBuffer else { throw LockScreenError.encoder }
                let phase = Double(index) / Double(frameCount) * 2 * Double.pi
                let time = loop.map { 11 + Double(index) / Double(frameCount) * $0 / motion }
                    ?? 11 + (1 - cos(phase)) * Double(seconds) / 5 * settings.speed
                let frame = FlightFrame.loop(settings.theme, time: time)
                try await renderer.renderVideoFrame(frame, settings: settings, into: pixelBuffer)
                guard adaptor.append(pixelBuffer, withPresentationTime: CMTime(value: Int64(index), timescale: fps)) else {
                    throw writer.error ?? LockScreenError.encoder
                }
                if index % 8 == 0 { progress(Double(index) / Double(frameCount)) }
            }
            writer.endSession(atSourceTime: CMTime(value: Int64(frameCount), timescale: fps))
            input.markAsFinished()
            await writer.finishWriting()
            guard writer.status == .completed else { throw writer.error ?? LockScreenError.encoder }
            let image = try renderer.previewImage(frame: .loop(settings.theme, time: 11), settings: settings,
                                                  size: CGSize(width: 768, height: 432))
            guard let destination = CGImageDestinationCreateWithURL(poster as CFURL, UTType.jpeg.identifier as CFString,
                                                                    1, nil) else { throw LockScreenError.encoder }
            CGImageDestinationAddImage(destination, image, nil)
            guard CGImageDestinationFinalize(destination) else { throw LockScreenError.encoder }
            progress(1)
        } catch {
            if writer.status == .writing { writer.cancelWriting() }
            throw error
        }
    }
}

struct AerialCatalog {
    private static let category = "32D160FA-B371-438E-95D8-A00E8E21200F"
    private static let subcategory = "C5276E6C-50C3-412D-88F5-28615A980A66"
    private static let manifestOverrideKey = "AerialManifestLocalPathOverride"
    private let base: URL

    init(base: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/com.apple.wallpaper/aerials")) {
        self.base = base
    }

    private var manifest: URL { base.appendingPathComponent("manifest/entries.json") }
    private var preferences: UserDefaults? { UserDefaults(suiteName: "com.apple.wallpaper.aerial") }
    var galleryUsesLocalManifest: Bool {
        preferences?.string(forKey: Self.manifestOverrideKey) == manifest.path
    }

    func updateDisplayNames() throws {
        let (original, current) = try catalogData()
        var root = current
        var assets = current["assets"] as? [[String: Any]] ?? []
        var categories = current["categories"] as? [[String: Any]] ?? []
        var changed = false
        for index in assets.indices where (assets[index]["categories"] as? [String])?.contains(Self.category) == true {
            for key in ["localizedNameKey", "accessibilityLabel"] {
                if let label = assets[index][key] as? String, label.hasPrefix("Windowflight · ") {
                    assets[index][key] = "Wayline" + label.dropFirst("Windowflight".count)
                    changed = true
                }
            }
        }
        if let index = categories.firstIndex(where: { $0["id"] as? String == Self.category }),
           categories[index]["localizedNameKey"] as? String == "Windowflight" {
            categories[index]["localizedNameKey"] = "Wayline"
            categories[index]["localizedDescriptionKey"] = "Wayline journeys"
            var groups = categories[index]["subcategories"] as? [[String: Any]] ?? []
            for group in groups.indices where groups[group]["id"] as? String == Self.subcategory {
                groups[group]["localizedNameKey"] = "Wayline"
                groups[group]["localizedDescriptionKey"] = "Wayline journeys"
            }
            categories[index]["subcategories"] = groups
            changed = true
        }
        guard changed else { return }
        root["assets"] = assets
        root["categories"] = categories
        guard try Data(contentsOf: manifest) == original else { throw LockScreenError.catalogChanged }
        try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]).write(to: manifest, options: .atomic)
    }

    func useLocalManifestInGallery() throws {
        guard let preferences else { throw LockScreenError.catalogUnavailable }
        let existing = preferences.string(forKey: Self.manifestOverrideKey)
        guard existing == nil || existing == manifest.path else { throw LockScreenError.otherManifest }
        preferences.set(manifest.path, forKey: Self.manifestOverrideKey)
    }

    func restoreSystemGallery() throws {
        guard galleryUsesLocalManifest else { return }
        let (_, root) = try catalogData()
        let assets = root["assets"] as? [[String: Any]] ?? []
        let ownIDs = Set(assets.compactMap { asset -> String? in
            guard (asset["categories"] as? [String])?.contains(Self.category) == true else { return nil }
            return (asset["id"] as? String)?.lowercased()
        })
        let store = base.deletingLastPathComponent().appendingPathComponent("Store/Index.plist")
        let data = try Data(contentsOf: store)
        let choices = try PropertyListSerialization.propertyList(from: data, format: nil)
        guard !containsSelection(in: choices, matching: ownIDs) else { throw LockScreenError.stillSelected }
        preferences?.removeObject(forKey: Self.manifestOverrideKey)
    }

    private func containsSelection(in value: Any, matching ids: Set<String>) -> Bool {
        if let dictionary = value as? [String: Any] {
            if dictionary["Provider"] as? String == "com.apple.wallpaper.choice.aerials",
               let encoded = dictionary["Configuration"] as? Data,
               let config = try? PropertyListSerialization.propertyList(from: encoded, format: nil) as? [String: Any],
               let id = config["assetID"] as? String, ids.contains(id.lowercased()) { return true }
            return dictionary.values.contains { containsSelection(in: $0, matching: ids) }
        }
        if let list = value as? [Any] {
            return list.contains { containsSelection(in: $0, matching: ids) }
        }
        return false
    }

    func title(for settings: RenderSettings) -> String {
        var title = "Wayline · \(settings.theme.title)"
        if settings.view == .openSky { title += " · Open View" }
        if settings.light == .blueHour { title += " · Blue Hour" }
        if settings.speed != 1 { title += String(format: " · %.2g×", settings.speed) }
        if settings.reducedMotion { title += " · Gentle" }
        return title
    }

    func contains(_ settings: RenderSettings) throws -> Bool {
        let (_, root) = try catalogData()
        let assets = root["assets"] as? [[String: Any]] ?? []
        return assets.contains { asset in
            guard asset["shotID"] as? String == key(for: settings),
                  let id = asset["id"] as? String, UUID(uuidString: id) != nil else { return false }
            let path = base.appendingPathComponent("videos/\(id).mov").path
            return FileManager.default.fileExists(atPath: path)
        }
    }

    func register(movie: URL, poster: URL, title: String, settings: RenderSettings) throws {
        let id = UUID().uuidString
        let folder = base.appendingPathComponent("videos", isDirectory: true)
        let videoFile = folder.appendingPathComponent("\(id).mov")
        let posterFile = folder.appendingPathComponent("\(id)-preview.jpg")
        let fm = FileManager.default
        let (data, root) = try catalogData()
        var edited = root
        var assets = root["assets"] as? [[String: Any]] ?? []
        var categories = root["categories"] as? [[String: Any]] ?? []

        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try fm.copyItem(at: movie, to: videoFile)
        do {
            try fm.copyItem(at: poster, to: posterFile)
            let asset: [String: Any] = [
                "id": id, "shotID": key(for: settings),
                "accessibilityLabel": title, "localizedNameKey": title,
                "previewImage": posterFile.absoluteString,
                "url-4K-SDR-240FPS": videoFile.absoluteString,
                "categories": [Self.category], "subcategories": [Self.subcategory],
                "includeInShuffle": false, "showInTopLevel": true,
                "preferredOrder": 0, "pointsOfInterest": [:] as [String: String]
            ]
            for index in assets.indices where assets[index]["localizedNameKey"] as? String == title
                && (assets[index]["categories"] as? [String])?.contains(Self.category) == true
                && assets[index]["shotID"] as? String != key(for: settings) {
                assets[index]["localizedNameKey"] = "\(title) · Previous"
                assets[index]["accessibilityLabel"] = "\(title) · Previous"
            }
            assets.insert(asset, at: 0)
            if let index = categories.firstIndex(where: { $0["id"] as? String == Self.category }) {
                categories[index] = category(for: id, poster: posterFile)
            } else {
                categories.insert(category(for: id, poster: posterFile), at: 0)
            }
            edited["assets"] = assets
            edited["categories"] = categories
            guard try Data(contentsOf: manifest) == data else { throw LockScreenError.catalogChanged }
            let backup = manifest.appendingPathExtension("windowflight-backup")
            if !fm.fileExists(atPath: backup.path) { try data.write(to: backup, options: .withoutOverwriting) }
            let output = try JSONSerialization.data(withJSONObject: edited, options: [.sortedKeys])
            try output.write(to: manifest, options: .atomic)
        } catch {
            try? fm.removeItem(at: videoFile)
            try? fm.removeItem(at: posterFile)
            throw error
        }
    }

    private func key(for settings: RenderSettings) -> String {
        let view = settings.view == .windowSeat ? "seat" : "open"
        let light = settings.light == .natural ? "natural" : "blue"
        let revision = settings.theme.roadside == nil ? 2 : 3
        return "windowflight-v\(revision)-\(settings.theme.rawValue)-\(view)-\(light)-\(settings.speed)-\(settings.reducedMotion)"
    }

    private func catalogData() throws -> (Data, [String: Any]) {
        guard let data = try? Data(contentsOf: manifest),
              let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["assets"] is [[String: Any]], root["categories"] is [[String: Any]] else {
            throw LockScreenError.catalogUnavailable
        }
        return (data, root)
    }

    private func category(for id: String, poster: URL) -> [String: Any] {
        let shared: [String: Any] = [
            "localizedNameKey": "Wayline", "localizedDescriptionKey": "Wayline journeys",
            "previewImage": poster.absoluteString, "representativeAssetID": id, "preferredOrder": -20
        ]
        var child = shared
        child["id"] = Self.subcategory
        var parent = shared
        parent["id"] = Self.category
        parent["subcategories"] = [child]
        return parent
    }
}

enum LockScreenError: LocalizedError {
    case encoder, catalogUnavailable, catalogChanged, otherManifest, stillSelected

    var errorDescription: String? {
        switch self {
        case .encoder: "macOS couldn’t encode this live wallpaper."
        case .catalogUnavailable: "Open Wallpaper settings and load the Aerial gallery, then try again."
        case .catalogChanged: "macOS refreshed the Wallpaper gallery while Wayline was adding the ride. Try again."
        case .otherManifest: "Another app is providing the Aerial gallery. Restore the system gallery from that app first."
        case .stillSelected: "Choose a different wallpaper and screen saver in System Settings before restoring the gallery."
        }
    }
}
