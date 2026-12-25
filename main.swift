import Cocoa
import SwiftUI
import Combine
import Carbon.HIToolbox

let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"

// MARK: - Interactive Overlay Window & Drag/Pat Controller

final class DeskPawOverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class DeskPawHostingView<Content: View>: NSHostingView<Content> {
    var onDragBegan: ((NSPoint) -> Void)?
    var onDragChanged: ((NSPoint) -> Void)?
    var onDragEnded: (() -> Void)?
    var onHeadPat: (() -> Void)?
    var onDoubleTap: (() -> Void)?

    private var dragOriginScreen: NSPoint?
    private var hasDragged = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleTap?()
            return
        }
        dragOriginScreen = NSEvent.mouseLocation
        hasDragged = false
        // Head region quick pat feedback
        let loc = convert(event.locationInWindow, from: nil)
        let normY = loc.y / max(bounds.height, 1)
        if normY > 0.36 {
            onHeadPat?()
        }
        onDragBegan?(NSEvent.mouseLocation)
    }

    override func mouseDragged(with event: NSEvent) {
        hasDragged = true
        onDragChanged?(NSEvent.mouseLocation)
    }

    override func mouseUp(with event: NSEvent) {
        onDragEnded?()
        if !hasDragged {
            onHeadPat?()
        }
    }
}

// MARK: - App Delegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let prefs = DeskPawPreferences.shared
    private let engine = DeskPawStateEngine.shared
    private let updater = UpdateStateStore.shared

    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var overlayPanel: DeskPawOverlayPanel!
    private var studioWindow: NSWindow?

    private var animTimer: Timer?
    private var lastTickTime: TimeInterval = Date().timeIntervalSinceReferenceDate
    private var dragStartMouse: NSPoint = .zero
    private var dragStartOrigin: NSPoint = .zero

    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var globalMouseMonitor: Any?
    private var globalMoveMonitor: Any?
    private var globalScrollMonitor: Any?
    private var cancellables: Set<AnyCancellable> = []
    private var hotKeyRef: EventHotKeyRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupOverlayWindow()
        setupMenuBar()
        setupMonitors()
        setupHotKey()
        bindPreferences()
        startAnimationLoop()

        if !UserDefaults.standard.bool(forKey: "deskpaw.firstLaunchTracked") {
            UserDefaults.standard.set(true, forKey: "deskpaw.firstLaunchTracked")
            DeskPawTelemetry.send(event: "app_first_launch", version: appVersion)
        }
        updater.check(currentVersion: appVersion)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let m = globalKeyMonitor { NSEvent.removeMonitor(m) }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m) }
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = globalMoveMonitor { NSEvent.removeMonitor(m) }
        if let m = globalScrollMonitor { NSEvent.removeMonitor(m) }
        animTimer?.invalidate()
    }

    // MARK: - Overlay Window

    private func setupOverlayWindow() {
        let baseSize = DeskPawSceneView.baseSize
        let size = NSSize(width: baseSize.width * prefs.scale, height: baseSize.height * prefs.scale)
        let origin = initialOrigin(for: size)

        let panel = DeskPawOverlayPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.level = prefs.alwaysOnTop ? .screenSaver : .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = prefs.clickThrough

        let scene = DeskPawSceneView(prefs: prefs, engine: engine, interactive: true, previewScale: prefs.scale)
        let host = DeskPawHostingView(rootView: scene)
        host.onHeadPat = { [weak self] in
            self?.engine.triggerHeadPat()
        }
        host.onDoubleTap = { [weak self] in
            self?.openStudioWindow()
        }
        host.onDragBegan = { [weak self] screenPt in
            guard let self else { return }
            self.dragStartMouse = screenPt
            self.dragStartOrigin = self.overlayPanel.frame.origin
        }
        host.onDragChanged = { [weak self] screenPt in
            guard let self else { return }
            self.engine.setLifted(true)
            let dx = screenPt.x - self.dragStartMouse.x
            let dy = screenPt.y - self.dragStartMouse.y
            let nextOrigin = NSPoint(x: self.dragStartOrigin.x + dx, y: self.dragStartOrigin.y + dy)
            self.overlayPanel.setFrameOrigin(nextOrigin)
            self.prefs.windowX = Double(nextOrigin.x)
            self.prefs.windowY = Double(nextOrigin.y)
        }
        host.onDragEnded = { [weak self] in
            self?.engine.setLifted(false)
        }

        panel.contentView = host
        self.overlayPanel = panel

        if prefs.isVisible {
            panel.orderFrontRegardless()
        }
    }

    private func initialOrigin(for size: NSSize) -> NSPoint {
        if prefs.windowX >= 0 && prefs.windowY >= 0 {
            return NSPoint(x: prefs.windowX, y: prefs.windowY)
        }
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSPoint(x: screen.maxX - size.width - 28, y: screen.minY + 18)
    }

    private func refreshOverlayGeometry() {
        let baseSize = DeskPawSceneView.baseSize
        let size = NSSize(width: baseSize.width * prefs.scale, height: baseSize.height * prefs.scale)
        var frame = overlayPanel.frame
        frame.size = size
        overlayPanel.setFrame(frame, display: true)

        let scene = DeskPawSceneView(prefs: prefs, engine: engine, interactive: true, previewScale: prefs.scale)
        if let host = overlayPanel.contentView as? DeskPawHostingView<DeskPawSceneView> {
            host.rootView = scene
        }
        overlayPanel.ignoresMouseEvents = prefs.clickThrough
        overlayPanel.level = prefs.alwaysOnTop ? .screenSaver : .floating

        if prefs.isVisible {
            overlayPanel.orderFrontRegardless()
        } else {
            overlayPanel.orderOut(nil)
        }
    }

    // MARK: - Menu Bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let btn = statusItem.button {
            let img = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "DeskPaw")
            img?.isTemplate = true
            btn.image = img
            btn.target = self
            btn.action = #selector(togglePopover)
        }

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        rebuildPopoverContent()
    }

    private func rebuildPopoverContent() {
        let trusted = AXIsProcessTrusted()
        let h: CGFloat = trusted ? 424 : 468
        let view = DeskPawPopoverView(
            prefs: prefs,
            engine: engine,
            updater: updater,
            hasGlobalKeyPermission: trusted,
            onOpenStudio: { [weak self] in
                self?.popover.performClose(nil)
                self?.openStudioWindow()
            },
            onOpenInputPermissions: { [weak self] in
                self?.requestAccessibilityPrompt()
            },
            onTestTap: { [weak self] in
                guard let self else { return }
                self.engine.triggerHeadPat()
                KeySoundEngine.shared.play(for: self.prefs)
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
        let hc = NSHostingController(rootView: view)
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        let targetSize = NSSize(width: 336, height: h)
        hc.preferredContentSize = targetSize
        popover.contentSize = targetSize
        popover.contentViewController = hc
    }

    @objc private func togglePopover() {
        guard let btn = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            let trusted = AXIsProcessTrusted()
            let targetSize = NSSize(width: 336, height: trusted ? 424 : 468)
            if abs(popover.contentSize.height - targetSize.height) > 1 {
                rebuildPopoverContent()
            }
            popover.contentSize = targetSize
            popover.show(relativeTo: btn.bounds, of: btn, preferredEdge: .minY)
            DispatchQueue.main.async { [weak self] in
                self?.popover.contentViewController?.view.window?.makeKey()
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }

    private func openStudioWindow() {
        if let win = studioWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let view = DeskPawStudioView(prefs: prefs, engine: engine, updater: updater)
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 610),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "DeskPaw Studio"
        win.center()
        win.isReleasedWhenClosed = false
        win.contentViewController = NSHostingController(rootView: view)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.studioWindow = win
    }

    private func requestAccessibilityPrompt() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    // MARK: - Bindings & Global Hotkey (Option+Cmd+P toggles click-through lock)

    private func bindPreferences() {
        prefs.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.refreshOverlayGeometry()
                }
            }
            .store(in: &cancellables)
    }

    private func setupHotKey() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async {
                delegate.prefs.clickThrough.toggle()
            }
            return noErr
        }, 1, &eventType, selfPtr, nil)

        // Option + Cmd + P
        let hotKeyID = EventHotKeyID(signature: 0x44504157, id: 1)
        RegisterEventHotKey(35, UInt32(optionKey | cmdKey), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    // MARK: - Input Monitoring (In-Memory Only, Secure-Input Guarded)

    private func setupMonitors() {
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            DispatchQueue.main.async {
                self?.handleKeyEvent(event)
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            self?.handleKeyEvent(event)
            return event
        }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.engine.registerMouseClick(prefs: self.prefs)
            }
        }
        globalMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            DispatchQueue.main.async {
                self?.handleMouseMove()
            }
        }
        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            DispatchQueue.main.async {
                self?.engine.registerScroll(deltaY: Double(event.scrollingDeltaY) * 0.08)
            }
        }
    }

    private func handleKeyEvent(_ event: NSEvent) {
        let secure = prefs.closeEyesOnPasswords && IsSecureEventInputEnabled()
        let chars = secure ? nil : event.charactersIgnoringModifiers
        engine.registerKeyDown(
            keyCode: event.keyCode,
            characters: chars,
            prefs: prefs,
            secureInput: secure
        )
        if !secure {
            KeySoundEngine.shared.play(for: prefs)
        }
    }

    private func handleMouseMove() {
        guard prefs.trackMouseEyes || prefs.deskSetup == .drawingTablet else { return }
        let pt = NSEvent.mouseLocation
        let frame = overlayPanel.frame
        let center = NSPoint(x: frame.midX, y: frame.midY + frame.height * 0.14)
        let screenW = NSScreen.main?.frame.width ?? 1440
        let screenH = NSScreen.main?.frame.height ?? 900
        let nx = (pt.x - center.x) / (screenW * 0.35)
        let ny = (center.y - pt.y) / (screenH * 0.35)
        engine.registerMouseMove(normScreenX: Double(nx), normScreenY: Double(ny), prefs: prefs)
    }

    private func startAnimationLoop() {
        lastTickTime = Date().timeIntervalSinceReferenceDate
        animTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = Date().timeIntervalSinceReferenceDate
                let dt = now - self.lastTickTime
                self.lastTickTime = now
                self.engine.advance(dt: dt, prefs: self.prefs, now: now)
            }
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
