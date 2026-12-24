import AppKit
import Combine
import SwiftUI
import ServiceManagement

@main
@MainActor
enum WaylineApp {
    static func main() {
        let app = NSApplication.shared
        let controller = AppController()
        app.setActivationPolicy(.accessory)
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
    }
}

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let state = FlightState()
    private let lockScreen = LockScreen()
    private var lastTarget: DisplayTarget?
    private var renderer: FlightRenderer!
    private var settingsWindow: NSWindow?
    private var libraryPresentation: LibraryPresentation?
    private var preview: FlightSurface?
    private var desktop: [DesktopWindow] = []
    private var statusItem: NSStatusItem?
    private var subscription: AnyCancellable?
    private var screenAsleep = false
    private var screenLocked = false
    private var sessionInactive = false
    private var systemAsleep = false
    private var suspended: Bool { screenAsleep || screenLocked || sessionInactive || systemAsleep }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            renderer = try FlightRenderer(resources: FlightRenderer.appResourceURL)
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
            return
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = menuBarMark()
        item.button?.toolTip = "Wayline"
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        subscription = state.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.stateChanged() }

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(workspaceChanged(_:)),
                              name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(workspaceChanged(_:)),
                              name: NSWorkspace.screensDidWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(workspaceChanged(_:)),
                              name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(workspaceChanged(_:)),
                              name: NSWorkspace.didWakeNotification, object: nil)
        workspace.addObserver(self, selector: #selector(workspaceChanged(_:)),
                              name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        workspace.addObserver(self, selector: #selector(workspaceChanged(_:)),
                              name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(powerChanged),
                                               name: .NSProcessInfoPowerStateDidChange, object: nil)
        let system = DistributedNotificationCenter.default()
        system.addObserver(self, selector: #selector(workspaceChanged(_:)), name: .init("com.apple.screenIsLocked"), object: nil)
        system.addObserver(self, selector: #selector(workspaceChanged(_:)), name: .init("com.apple.screenIsUnlocked"), object: nil)
        if state.desktopActive { rebuildDesktop() }
        showSettings()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if state.desktopActive { rebuildDesktop() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    func windowDidChangeOcclusionState(_ notification: Notification) { updateSurfaces() }

    func windowDidResize(_ notification: Notification) { positionWindowTitle() }

    func windowWillUseStandardFrame(_ window: NSWindow, defaultFrame: NSRect) -> NSRect {
        window.screen?.visibleFrame ?? defaultFrame
    }

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === settingsWindow {
            preview?.update(visible: false)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(menuItem("Open Wayline", action: #selector(showSettings), key: "o"))
        menu.addItem(menuItem(state.desktopActive ? "Remove Live Wallpaper" : "Apply Live Wallpaper",
                              action: #selector(toggleDesktop)))
        menu.addItem(menuItem(state.paused ? "Resume Journey" : "Pause Journey",
                              action: #selector(togglePause), key: "p"))
        let themes = NSMenu()
        for theme in Theme.allCases {
            let item = menuItem("\(theme.journey.vehicle) · \(theme.title)", action: #selector(selectTheme(_:)))
            item.representedObject = theme.rawValue
            item.state = state.settings.theme == theme ? .on : .off
            themes.addItem(item)
        }
        let pick = NSMenuItem(title: "Journeys", action: nil, keyEquivalent: "")
        pick.submenu = themes
        menu.addItem(pick)
        menu.addItem(menuItem("Prepare Lock Screen Aerial", action: #selector(prepareLockScreen)))
        menu.addItem(.separator())
        menu.addItem(menuItem("Quit Wayline", action: #selector(quit), key: "q"))
    }

    private func menuItem(_ name: String, action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: name, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let surface = renderer.makeSurface(state: state)
            preview = surface
            let presentation = LibraryPresentation(launchAtLogin: SMAppService.mainApp.status == .enabled)
            libraryPresentation = presentation
            let root = FlightLibrary(state: state, lockScreen: lockScreen, surface: surface,
                                     toggleDesktop: { [weak self] in self?.toggleDesktop() },
                                     prepareLockScreen: { [weak self] in self?.prepareLockScreen() },
                                     setLaunchAtLogin: { [weak self] in self?.setLaunchAtLogin($0) ?? false },
                                     presentation: presentation)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 705),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "Wayline"
            window.appearance = NSAppearance(named: .darkAqua)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.backgroundColor = NSColor(red: 0.055, green: 0.069, blue: 0.086, alpha: 1)
            window.contentMinSize = NSSize(width: 900, height: 575)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: root)
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
        positionWindowTitle()
        updateSurfaces()
    }

    private func positionWindowTitle() {
        guard let window = settingsWindow, let content = window.contentView,
              let zoom = window.standardWindowButton(.zoomButton), !zoom.isHidden,
              let libraryPresentation else { return }
        let bounds = content.convert(zoom.convert(zoom.bounds, to: nil), from: nil)
        let centerY = content.isFlipped ? bounds.midY : content.bounds.height - bounds.midY
        guard centerY > 0, centerY < 42 else { return }
        let anchor = CGPoint(x: bounds.maxX + 12, y: centerY)
        if libraryPresentation.titleAnchor != anchor { libraryPresentation.titleAnchor = anchor }
    }

    private func menuBarMark() -> NSImage {
        let mark = NSImage(size: NSSize(width: 18, height: 16), flipped: false) { _ in
            NSColor.black.setStroke()
            let window = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 1.6, width: 15, height: 12.8),
                                      xRadius: 3.7, yRadius: 3.7)
            window.lineWidth = 1.35
            window.stroke()

            let horizon = NSBezierPath()
            horizon.move(to: NSPoint(x: 4.1, y: 6.2))
            horizon.line(to: NSPoint(x: 7.2, y: 9.6))
            horizon.line(to: NSPoint(x: 9.5, y: 7.3))
            horizon.line(to: NSPoint(x: 11.1, y: 8.7))
            horizon.line(to: NSPoint(x: 13.9, y: 6.2))
            horizon.lineWidth = 1.05
            horizon.lineCapStyle = .round
            horizon.lineJoinStyle = .round
            horizon.stroke()
            return true
        }
        mark.isTemplate = true
        mark.accessibilityDescription = "Wayline"
        return mark
    }

    @objc private func toggleDesktop() {
        state.setDesktopActive(!state.desktopActive)
        rebuildDesktop()
    }

    @objc private func togglePause() { state.togglePause() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func selectTheme(_ item: NSMenuItem) {
        if let value = item.representedObject as? String, let theme = Theme(rawValue: value) { state.select(theme) }
    }

    @objc private func prepareLockScreen() {
        lockScreen.prepare(settings: state.settings, renderer: renderer)
    }

    private func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            if let settingsWindow { NSAlert(error: error).beginSheetModal(for: settingsWindow) }
        }
        return SMAppService.mainApp.status == .enabled
    }

    private func stateChanged() {
        if state.desktopActive && lastTarget != state.displayTarget { rebuildDesktop() }
        else { updateSurfaces() }
    }

    @objc private func workspaceChanged(_ notification: Notification) {
        switch notification.name {
        case NSWorkspace.screensDidSleepNotification: screenAsleep = true
        case NSWorkspace.screensDidWakeNotification: screenAsleep = false
        case NSWorkspace.willSleepNotification: systemAsleep = true
        case NSWorkspace.didWakeNotification: systemAsleep = false
        case NSWorkspace.sessionDidResignActiveNotification: sessionInactive = true
        case NSWorkspace.sessionDidBecomeActiveNotification: sessionInactive = false
        case .init("com.apple.screenIsLocked"): screenLocked = true
        case .init("com.apple.screenIsUnlocked"): screenLocked = false
        default: break
        }
        state.setSuspended(suspended)
        updateSurfaces()
    }

    @objc private func powerChanged() { updateSurfaces() }

    private func rebuildDesktop() {
        for item in desktop {
            item.surface.update(visible: false)
            item.window.orderOut(nil)
        }
        desktop.removeAll()

        if state.desktopActive {
            lastTarget = state.displayTarget
            let screens = state.displayTarget == .all ? NSScreen.screens : Array(NSScreen.screens.prefix(1))
            desktop = screens.map { screen in
                let surface = renderer.makeSurface(state: state)
                let window = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                                      backing: .buffered, defer: false)
                window.setFrame(screen.frame, display: false)
                window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
                window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
                window.backgroundColor = .black
                window.ignoresMouseEvents = true
                window.isExcludedFromWindowsMenu = true
                window.isReleasedWhenClosed = false
                window.contentView = surface
                window.orderBack(nil)
                return DesktopWindow(window: window, surface: surface)
            }
        }
        updateSurfaces()
    }

    private func updateSurfaces() {
        let previewVisible = settingsWindow?.isVisible == true
            && settingsWindow?.occlusionState.contains(.visible) == true
        preview?.update(visible: !suspended && previewVisible)
        for item in desktop { item.surface.update(visible: !suspended) }
    }

    private struct DesktopWindow {
        let window: NSWindow
        let surface: FlightSurface
    }
}
