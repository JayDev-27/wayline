import AppKit
import CoreVideo
import MetalKit

@MainActor
final class FlightRenderer {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let loader: MTKTextureLoader
    private let resources: URL
    private let videoTextureCache: CVMetalTextureCache?
    private var textures: [String: MTLTexture] = [:]
    private var recent: [String] = []

    init(resources: URL) throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw RendererError.noMetal
        }
        let shaderURL = resources.appendingPathComponent("Flight.metal")
        let source = try String(contentsOf: shaderURL, encoding: .utf8)
        let library = try device.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "flightVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "flightFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        self.device = device
        self.queue = queue
        self.resources = resources
        loader = MTKTextureLoader(device: device)
        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache)
        videoTextureCache = cache
    }

    static var appResourceURL: URL {
        #if SWIFT_PACKAGE
        if !FileManager.default.fileExists(atPath: Bundle.main.resourceURL?
            .appendingPathComponent("Flight.metal").path ?? ""),
           let resources = Bundle.module.resourceURL {
            return resources.appendingPathComponent("Resources")
        }
        #endif
        return Bundle.main.resourceURL ?? Bundle.main.bundleURL
    }

    func makeSurface(state: FlightState) -> FlightSurface {
        FlightSurface(device: device, renderer: self, state: state)
    }

    func draw(_ view: MTKView, frame: FlightFrame, settings: RenderSettings, reduceMotion: Bool) {
        guard let descriptor = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let commandBuffer = queue.makeCommandBuffer() else { return }
        let size = view.drawableSize
        guard encode(descriptor, commandBuffer: commandBuffer, size: size,
                     frame: frame, settings: settings, reduceMotion: reduceMotion) else { return }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    func previewImage(frame: FlightFrame, settings: RenderSettings, size: CGSize) throws -> CGImage {
        let width = Int(size.width)
        let height = Int(size.height)
        let textureDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        textureDescriptor.storageMode = .shared
        textureDescriptor.usage = .renderTarget
        let descriptor = MTLRenderPassDescriptor()
        guard let target = device.makeTexture(descriptor: textureDescriptor),
              let command = queue.makeCommandBuffer() else { throw RendererError.noImage }
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].storeAction = .store
        guard encode(descriptor, commandBuffer: command, size: size, frame: frame,
                     settings: settings, reduceMotion: settings.reducedMotion) else {
            throw RendererError.noImage
        }
        command.commit()
        command.waitUntilCompleted()
        if let error = command.error { throw error }
        var bytes = Data(count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            if let address = buffer.baseAddress {
                target.getBytes(address, bytesPerRow: width * 4,
                                from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            }
        }
        let bitmap = CGBitmapInfo.byteOrder32Little.union(
            CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue))
        guard let provider = CGDataProvider(data: bytes as CFData),
              let result = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                   bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                   bitmapInfo: bitmap, provider: provider, decode: nil,
                                   shouldInterpolate: true, intent: .defaultIntent) else {
            throw RendererError.noImage
        }
        return result
    }

    func renderVideoFrame(_ frame: FlightFrame, settings: RenderSettings, into pixelBuffer: CVPixelBuffer) async throws {
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        var image: CVMetalTexture?
        guard let videoTextureCache,
              CVMetalTextureCacheCreateTextureFromImage(kCFAllocatorDefault, videoTextureCache,
                  pixelBuffer, nil, .bgra8Unorm, width, height, 0, &image) == kCVReturnSuccess,
              let image, let target = CVMetalTextureGetTexture(image),
              let command = queue.makeCommandBuffer() else { throw RendererError.noImage }
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].storeAction = .store
        guard encode(descriptor, commandBuffer: command, size: CGSize(width: width, height: height),
                     frame: frame, settings: settings, reduceMotion: settings.reducedMotion) else {
            throw RendererError.noImage
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            command.addCompletedHandler { result in
                if let error = result.error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
            command.commit()
        }
        withExtendedLifetime(image) {}
    }

    private func encode(_ descriptor: MTLRenderPassDescriptor, commandBuffer: MTLCommandBuffer,
                        size: CGSize, frame: FlightFrame, settings: RenderSettings, reduceMotion: Bool) -> Bool {
        guard let background = texture(frame.panorama, ext: "jpg"),
              let foreground = texture(settings.journey.foreground, ext: "png") else { return false }
        let roadside = settings.theme.roadside
        let next: MTLTexture
        if let roadside {
            guard let panorama = texture(roadside.alternatePanorama, ext: "jpg") else { return false }
            next = panorama
        } else {
            next = frame.blend > 0 ? texture(frame.nextPanorama, ext: "jpg") ?? background : background
        }
        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return false }
        let leg = frame.leg.flatMap { FlightLeg.allCases.firstIndex(of: $0) }.map { Float($0 + 1) } ?? 0
        let time = frame.leg == .arrival
            ? min(frame.time, Float(FlightLeg.end - 4))
            : frame.time
        var uniforms = [
            SIMD4<Float>(time, Float(size.width / max(1, size.height)), settings.journey.shaderStyle, leg),
            SIMD4<Float>(frame.blend, frame.progress, settings.view == .windowSeat ? 1 : 0,
                         settings.light == .blueHour ? 1 : 0),
            SIMD4<Float>(reduceMotion ? 0.18 : 1, roadside?.primaryRoadEdge ?? 0,
                         roadside?.alternateRoadEdge ?? 0, roadside?.wet == true ? 1 : 0)
        ]
        encoder.setRenderPipelineState(pipeline)
        uniforms.withUnsafeMutableBytes { bytes in
            if let address = bytes.baseAddress {
                encoder.setFragmentBytes(address, length: bytes.count, index: 0)
            }
        }
        encoder.setFragmentTexture(background, index: 0)
        encoder.setFragmentTexture(next, index: 1)
        encoder.setFragmentTexture(foreground, index: 2)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return true
    }

    private func texture(_ name: String, ext: String) -> MTLTexture? {
        if let existing = textures[name] {
            if let index = recent.firstIndex(of: name) { recent.remove(at: index) }
            recent.append(name)
            return existing
        }
        let url = resources.appendingPathComponent(name).appendingPathExtension(ext)
        guard let new = try? loader.newTexture(URL: url, options: [.SRGB: false, .generateMipmaps: true]) else {
            return nil
        }
        textures[name] = new
        recent.append(name)
        if recent.count > 6 { textures.removeValue(forKey: recent.removeFirst()) }
        return new
    }
}

enum RendererError: LocalizedError {
    case noMetal, noImage
    var errorDescription: String? {
        switch self {
        case .noMetal: "Wayline needs a display with Metal support."
        case .noImage: "Wayline couldn’t render this journey."
        }
    }
}

@MainActor
final class FlightSurface: MTKView, MTKViewDelegate {
    private let renderer: FlightRenderer
    private let state: FlightState

    init(device: MTLDevice, renderer: FlightRenderer, state: FlightState) {
        self.renderer = renderer
        self.state = state
        super.init(frame: .zero, device: device)
        colorPixelFormat = .bgra8Unorm
        autoResizeDrawable = true
        isPaused = true
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func previewSnapshot() -> CGImage? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = min(1, 1100 / bounds.width)
        let size = CGSize(width: (bounds.width * scale).rounded(.up),
                          height: (bounds.height * scale).rounded(.up))
        var settings = state.settings
        settings.reducedMotion = settings.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        return try? renderer.previewImage(frame: state.sample(), settings: settings, size: size)
    }

    func update(visible: Bool) {
        preferredFramesPerSecond = state.lowPower || ProcessInfo.processInfo.isLowPowerModeEnabled ? 15 : 30
        let freeze = state.paused || state.finished
        enableSetNeedsDisplay = visible && freeze
        isPaused = freeze || !visible
        if visible && isPaused { draw() }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        if enableSetNeedsDisplay { needsDisplay = true }
    }

    func draw(in view: MTKView) {
        renderer.draw(view, frame: state.sample(), settings: state.settings,
                      reduceMotion: state.settings.reducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        if state.finished { isPaused = true }
    }
}
