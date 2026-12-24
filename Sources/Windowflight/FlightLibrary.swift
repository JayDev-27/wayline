import MetalKit
import SwiftUI

@MainActor
final class LibraryPresentation: ObservableObject {
    @Published var showLockScreen = false
    @Published var showPreferences = false
    @Published var showSceneOptions = false
    @Published var showAircraft = false
    @Published var launchAtLogin: Bool
    @Published var titleAnchor = CGPoint(x: 76, y: 14)
    @Published private(set) var outgoingFrame: CGImage?
    @Published private(set) var outgoingOpacity: Double = 0

    private var previewTransition: Task<Void, Never>?

    init(launchAtLogin: Bool) { self.launchAtLogin = launchAtLogin }

    func dissolveFrom(_ image: CGImage?) {
        previewTransition?.cancel()
        outgoingFrame = image
        outgoingOpacity = image == nil ? 0 : 1
        guard image != nil else { return }
        previewTransition = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(24))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.easeOut(duration: 0.34)) { self.outgoingOpacity = 0 }
            try? await Task.sleep(for: .milliseconds(360))
            if !Task.isCancelled { self.outgoingFrame = nil }
        }
    }
}

struct FlightLibrary: View {
    @ObservedObject var state: FlightState
    @ObservedObject var lockScreen: LockScreen
    let surface: FlightSurface
    let toggleDesktop: () -> Void
    let prepareLockScreen: () -> Void
    let setLaunchAtLogin: (Bool) -> Bool
    @ObservedObject var presentation: LibraryPresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let shelfColor = Color(red: 0.066, green: 0.072, blue: 0.086)
    private let accent = Color(red: 0.30, green: 0.60, blue: 1.0)
    private let tabWidth: CGFloat = 72
    private let tabSpacing: CGFloat = 2
    private let tabInset: CGFloat = 4
    private var theme: Theme { state.settings.theme }

    var body: some View {
        VStack(spacing: 0) {
            hero
                .frame(minHeight: 416)
            libraryShelf
        }
        .background(shelfColor)
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $presentation.showLockScreen) { lockScreenSheet }
        .sheet(isPresented: $presentation.showAircraft) { AircraftSheet() }
    }

    private var hero: some View {
        ZStack {
            Color.black

            SurfaceView(surface: surface)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Live \(theme.title) · \(theme.journey.seat)")
                .accessibilityAddTraits(.isImage)

            if let frame = presentation.outgoingFrame {
                GeometryReader { bounds in
                    Image(decorative: frame, scale: 1)
                        .resizable()
                        .frame(width: bounds.size.width, height: bounds.size.height)
                }
                .opacity(presentation.outgoingOpacity)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }

            LinearGradient(stops: [
                .init(color: .black.opacity(0.58), location: 0),
                .init(color: .clear, location: 0.30),
                .init(color: .clear, location: 0.54),
                .init(color: .black.opacity(0.74), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            VStack(spacing: 0) {
                toolbar
                Spacer(minLength: 16)
                HStack(alignment: .bottom, spacing: 18) {
                    sceneTitle
                    Spacer(minLength: 0)
                    playerControls
                }
                .padding(.horizontal, 27)
                .padding(.bottom, 26)
            }
        }
        .foregroundStyle(.white)
        .overlay(alignment: .topLeading) {
            Text("Wayline")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 3)
                .frame(height: presentation.titleAnchor.y * 2)
                .padding(.leading, presentation.titleAnchor.x)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .clipped()
    }

    private var toolbar: some View {
        GeometryReader { geometry in
            let count = CGFloat(Journey.allCases.count)
            let pickerWidth = count * tabWidth + (count - 1) * tabSpacing + 2 * tabInset
            let sideWidth = max(0, (geometry.size.width - pickerWidth) / 2)

            HStack(spacing: 0) {
                TitleBarDragArea().frame(width: sideWidth)
                vehiclePicker.padding(.top, 8)
                HStack(spacing: 0) {
                    TitleBarDragArea()
                    navigationControls
                        .fixedSize()
                        .padding(.top, 8)
                    TitleBarDragArea().frame(width: 17)
                }
                .frame(width: sideWidth)
            }
            .frame(height: geometry.size.height)
        }
        .frame(height: 46)
    }

    private var vehiclePicker: some View {
        let selection = Journey.allCases.firstIndex(of: theme.journey) ?? 0
        return HStack(spacing: tabSpacing) {
            ForEach(Journey.allCases) { vehicle in
                let selected = theme.journey == vehicle
                Button {
                    guard vehicle != theme.journey,
                          let first = Theme.allCases.first(where: { $0.journey == vehicle }) else { return }
                    selectTheme(first)
                } label: {
                    Label(vehicle.shortTitle, systemImage: vehicle.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(selected ? 1 : 0.80))
                        .frame(width: tabWidth, height: 30)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(vehicle.vehicle)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .background(alignment: .leading) {
            Capsule()
                .fill(.white.opacity(0.24))
                .overlay { Capsule().strokeBorder(.white.opacity(0.15), lineWidth: 0.65) }
                .frame(width: tabWidth, height: 30)
                .offset(x: CGFloat(selection) * (tabWidth + tabSpacing))
                .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.83), value: selection)
        }
        .padding(tabInset)
        .floatingGlass()
    }

    private func selectTheme(_ item: Theme) {
        guard item != theme else { return }
        presentation.dissolveFrom(reduceMotion ? nil : surface.previewSnapshot())
        state.select(item)
    }

    private var navigationControls: some View {
        GlassGroup {
            Button { presentation.showLockScreen = true } label: {
                Label("Lock Screen", systemImage: "lock")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 7)
                    .frame(height: 28)
            }
            .glassButton()

            Button { presentation.showPreferences.toggle() } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 24, height: 28)
            }
            .glassButton()
            .accessibilityLabel("Playback Settings")
            .help("Playback Settings")
            .popover(isPresented: $presentation.showPreferences, arrowEdge: .bottom) {
                preferences
            }
        }
    }

    private var sceneTitle: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(theme.title)
                .font(.system(size: 45, weight: .semibold))
                .tracking(-1.9)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 9) {
                Text(theme.journey.seat)
                if state.fullFlight {
                    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                        Text(state.sample().leg?.rawValue ?? "Cruise")
                    }
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.78))
        }
        .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
    }

    private var playerControls: some View {
        GlassGroup {
            let pauseLabel = state.paused ? "Resume Journey" : "Pause Journey"
            Button(action: state.togglePause) {
                Image(systemName: state.paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 27, height: 33)
            }
            .glassButton()
            .accessibilityLabel(pauseLabel)
            .help(pauseLabel)

            Button { presentation.showSceneOptions.toggle() } label: {
                Label("View", systemImage: "viewfinder")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 7)
                    .frame(height: 33)
            }
            .glassButton()
            .accessibilityLabel("Scene Settings")
            .help("View and lighting")
            .popover(isPresented: $presentation.showSceneOptions, arrowEdge: .top) { sceneOptions }

            Button(action: toggleDesktop) {
                Label(state.desktopActive ? "Remove Wallpaper" : "Apply Wallpaper",
                      systemImage: state.desktopActive ? "xmark" : "display")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 10)
                    .frame(height: 33)
            }
            .glassButton(prominent: !state.desktopActive)
            .tint(state.desktopActive ? .white.opacity(0.24) : accent)
        }
    }

    private var libraryShelf: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Themes")
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                ForEach(Theme.allCases.filter { $0.journey == theme.journey }) { item in
                    themeCard(item)
                }
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 15)
        .padding(.bottom, 18)
        .background(shelfColor)
    }

    private func themeCard(_ item: Theme) -> some View {
        let selected = item == theme
        return Button {
            selectTheme(item)
        } label: {
            ZStack(alignment: .bottomLeading) {
                Color.black
                if let image = NSImage(contentsOf: FlightRenderer.appResourceURL
                    .appendingPathComponent(item.panorama).appendingPathExtension("jpg")) {
                    GeometryReader { geometry in
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .clipped()
                    }
                }
                LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .center, endPoint: .bottom)
                HStack {
                    Text(item.title).lineLimit(1)
                    Spacer(minLength: 3)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, accent)
                            .accessibilityHidden(true)
                    }
                }
                .font(.system(size: 13, weight: .semibold))
                .padding(11)
                .foregroundStyle(.white)
            }
            .frame(height: 87)
            .clipShape(.rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(selected ? accent : .white.opacity(0.13), lineWidth: selected ? 2 : 1)
            }
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var sceneOptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Scene Settings").font(.headline).accessibilityAddTraits(.isHeader)
            Picker("View", selection: $state.settings.view) {
                ForEach(FlightView.allCases) { view in
                    Text(view == .windowSeat && theme.journey == .bike ? "Helmet View" : view.rawValue)
                        .tag(view)
                }
            }
            Picker("Lighting", selection: $state.settings.light) {
                ForEach(FlightLight.allCases) { Text($0.rawValue).tag($0) }
            }
            if theme.journey == .plane {
                Divider()
                Menu("Flight mode") {
                    Button("Continuous Cruise") { state.setFullFlight(false) }
                    Button("Start Full Flight") { state.setFullFlight(true) }
                    Divider()
                    ForEach(FlightLeg.allCases) { leg in
                        Button(leg.rawValue) { state.jump(to: leg) }
                    }
                }
                Button("View Full Aircraft", systemImage: "view.3d") {
                    presentation.showSceneOptions = false
                    presentation.showAircraft = true
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(16)
        .frame(width: 250)
    }

    private var preferences: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Playback Settings").font(.headline).accessibilityAddTraits(.isHeader)
            Picker("Displays", selection: $state.displayTarget) {
                ForEach(DisplayTarget.allCases) { Text($0.rawValue).tag($0) }
            }
            HStack {
                Text("Speed")
                Slider(value: Binding(get: { state.settings.speed }, set: state.setSpeed), in: 0.25...2, step: 0.25)
                    .accessibilityLabel("Journey speed")
                Text(String(format: "%.2g×", state.settings.speed)).monospacedDigit().frame(width: 34)
            }
            Divider()
            Toggle("Battery Saver", isOn: $state.lowPower).help("Limit animation to 15 frames per second")
            Toggle("Gentler Motion", isOn: $state.settings.reducedMotion)
            Toggle("Open at Login", isOn: Binding(get: { presentation.launchAtLogin }, set: { presentation.launchAtLogin = setLaunchAtLogin($0) }))
        }
        .padding(16)
        .frame(width: 285)
    }

    private var lockScreenSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Lock Screen", systemImage: "lock").font(.title2)
            if lockScreen.available {
                Text("Prepare \(theme.title) as a macOS Aerial, then select it in Wallpaper settings.")
                    .foregroundStyle(.secondary)
                if let progress = lockScreen.progress {
                    ProgressView("Rendering the Aerial…", value: progress)
                }
                if let message = lockScreen.message { Text(message).foregroundStyle(.secondary) }
                if lockScreen.galleryPrepared && lockScreen.progress == nil {
                    Button("Restore macOS Gallery", action: lockScreen.restoreGallery)
                }
            } else {
                Text("Animated Lock Screen support requires macOS 26 or later.")
            }
            HStack {
                Button("Done") { presentation.showLockScreen = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Wallpaper Settings", action: lockScreen.openSettings)
                if lockScreen.progress == nil {
                    Button("Prepare Aerial", action: prepareLockScreen)
                        .buttonStyle(.borderedProminent)
                        .disabled(!lockScreen.available)
                } else {
                    Button("Cancel Render", action: lockScreen.cancel)
                }
            }
        }
        .padding(22)
        .frame(width: 480)
    }
}

private struct GlassGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 7) {
                HStack(spacing: 8) { content }
            }
        } else {
            HStack(spacing: 8) { content }
        }
    }
}

private extension View {
    @ViewBuilder
    func floatingGlass() -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: Capsule())
        } else {
            background(.regularMaterial, in: Capsule())
        }
    }

    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if prominent { buttonStyle(.glassProminent).buttonBorderShape(.capsule) }
            else { buttonStyle(.glass).buttonBorderShape(.capsule) }
        } else {
            if prominent { buttonStyle(.borderedProminent) }
            else { buttonStyle(.bordered) }
        }
    }
}

private struct SurfaceView: NSViewRepresentable {
    let surface: FlightSurface

    func makeNSView(context: Context) -> FlightSurface { surface }
    func updateNSView(_ view: FlightSurface, context: Context) {}
}

private struct TitleBarDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        private var dragStart: NSEvent?

        override var mouseDownCanMoveWindow: Bool { false }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window, !window.styleMask.contains(.fullScreen) else { return }
            dragStart = nil
            if event.clickCount == 2 {
                window.performZoom(self)
            } else if event.clickCount == 1 {
                dragStart = event
            }
        }

        override func mouseDragged(with event: NSEvent) {
            guard let dragStart else { return }
            self.dragStart = nil
            window?.performDrag(with: dragStart)
        }

        override func mouseUp(with event: NSEvent) { dragStart = nil }
    }
}

private extension Journey {
    var shortTitle: String {
        switch self {
        case .bike: "Bike"
        case .sleigh: "Sleigh"
        default: vehicle
        }
    }

    var symbol: String {
        switch self {
        case .plane: "airplane"
        case .train: "tram"
        case .car: "car.side"
        case .bike: "motorcycle"
        case .ship: "ferry"
        case .sleigh: "snowflake"
        }
    }
}
