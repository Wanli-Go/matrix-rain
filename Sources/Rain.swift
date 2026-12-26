import Cocoa
import SwiftUI

struct Startup { var welcome = false, greeting: [String] = [] }

/// One rain window. It remembers the display it belongs to and whether it was full screen there,
/// so it can go back when that display returns.
@MainActor final class RainController: NSObject, NSWindowDelegate {
    unowned let app: AppDelegate
    let window: NSWindow
    let rain = RainView()
    private let overlay = Overlay()
    private let input = InputView()
    private(set) var preferredDisplay: String
    private(set) var preferredFullScreen: Bool
    private var windowedFrame: NSRect
    private var afterExit: (() -> Void)?
    private var idleTimer: Timer?
    private var transitioning = false

    var isFullScreen: Bool { window.styleMask.contains(.fullScreen) }
    var state: WindowState { WindowState(display: preferredDisplay, fullScreen: preferredFullScreen, frame: windowedFrame) }
    private var titlebar: NSView? { window.standardWindowButton(.closeButton)?.superview }

    static func defaultFrame(on s: NSScreen) -> NSRect {
        let v = s.visibleFrame, h = v.height * (v.height > v.width ? 0.6 : 0.72)
        return NSSize(width: min(v.width * 0.8, h * 0.62), height: h).centered(in: v)
    }

    init(app: AppDelegate, frame: NSRect, display: String, fullScreen: Bool, startup: Startup) {
        self.app = app; preferredDisplay = display; preferredFullScreen = fullScreen; windowedFrame = frame
        window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.minSize = NSSize(width: 240, height: 320)
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        let text = NSHostingView(rootView: OverlayView(m: overlay))
        text.sizingOptions = []
        let root = NSView(frame: NSRect(origin: .zero, size: frame.size))
        root.wantsLayer = true                                 // otherwise the Metal layer draws over the text above it
        for v in [rain, text, input] as [NSView] { v.frame = root.bounds; v.autoresizingMask = [.width, .height]; root.addSubview(v) }
        root.setAccessibilityElement(true); root.setAccessibilityRole(.image); root.setAccessibilityLabel("Digital rain")
        input.controller = self
        window.contentView = root
        window.setFrame(frame, display: false)
        window.initialFirstResponder = input
        apply(Pref.rain)
        rain.held = app.paused
        updateTitle()
        Task { await begin(startup) }
        wake()                                                 // window buttons fade out on their own, even if the pointer never visits
    }

    // MARK: Rain & overlay

    private func begin(_ st: Startup) async {
        await overlay.greet(st.greeting)
        rain.started = true
        if st.welcome { try? await Task.sleep(for: .seconds(0.9)); overlay.show(card: "welcome") }
    }

    func apply(_ s: RainSettings) { rain.settings = s; overlay.theme = s.theme }
    func toast(_ s: String) { overlay.show(toast: s) }
    func showCard(_ kind: String) { overlay.show(card: kind) }
    func setVisible(_ v: Bool) { rain.shown = v }

    /// Replays a greeting over running rain, which dims while the text types.
    func greet(_ lines: [String]) {
        Task { rain.dimmed = rain.started; await overlay.greet(lines); rain.dimmed = false }
    }

    @discardableResult func dismissCard() -> Bool {
        guard let c = overlay.card else { return false }
        if c == "welcome" { UserDefaults.standard.set(true, forKey: "welcomed") }
        overlay.show(card: nil)
        return true
    }

    // MARK: Input

    func handleKey(_ e: NSEvent) -> Bool {
        guard e.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        if overlay.typing { overlay.skip(); return true }
        if e.keyCode == 53 {                                   // Esc: close a card, else leave full screen
            if !dismissCard(), isFullScreen { window.toggleFullScreen(nil) }
            return true
        }
        if dismissCard() { return true }                       // any key closes the welcome / shortcuts card
        switch e.keyCode {
        case 49: app.togglePause(nil)
        case 126: app.faster(nil)
        case 125: app.slower(nil)
        case 124: app.cycleTheme(1)
        case 123: app.cycleTheme(-1)
        default:
            switch e.charactersIgnoringModifiers?.lowercased() {
            case "g": app.cycleGlyphs()
            case "=", "+": app.larger(nil)
            case "-", "_": app.smaller(nil)
            case "f": window.toggleFullScreen(nil)
            case "?", "/", "h": showCard("help")
            default: return false
            }
        }
        return true
    }

    func click(_ e: NSEvent) {
        if overlay.typing { overlay.skip(); return }
        if dismissCard() { return }
        if e.clickCount == 2 { window.toggleFullScreen(nil) } else if !isFullScreen { window.performDrag(with: e) }
    }

    /// Pointer activity shows the window buttons; 2.5 s of stillness hides them and the cursor.
    func wake() {
        chrome(true)
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.idle() } }
    }

    func mouseLeft() { idleTimer?.invalidate(); chrome(false) }

    private func idle() {
        let p = NSEvent.mouseLocation, f = window.frame
        guard f.contains(p) else { chrome(false); return }
        if !isFullScreen && p.y > f.maxY - 36 { return }       // resting on the title bar buttons
        NSCursor.setHiddenUntilMouseMoves(true)
        chrome(false)
    }

    private func chrome(_ visible: Bool) {
        guard !isFullScreen, !transitioning, let bar = titlebar else { return }
        NSAnimationContext.runAnimationGroup { $0.duration = visible ? 0.15 : 0.5; bar.animator().alphaValue = visible ? 1 : 0 }
    }

    // MARK: Displays & full screen

    func move(to s: NSScreen, fullScreen fs: Bool, remember: Bool = true) {
        if remember { preferredDisplay = s.key; preferredFullScreen = fs }
        let go: () -> Void = { [weak self] in self?.place(on: s, fullScreen: fs) }
        if isFullScreen { afterExit = go; window.toggleFullScreen(nil) } else { go() }
    }

    private func place(on s: NSScreen, fullScreen fs: Bool) {
        window.setFrame(windowedFrame.size.centered(in: s.visibleFrame), display: true)
        if fs { enterFullScreenSoon(on: s) }
        updateTitle(); app.saveState()
    }

    /// Full screen goes to whichever display holds the window, so make sure it is on `s` first.
    func enterFullScreenSoon(on s: NSScreen? = nil) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, !self.isFullScreen else { return }
            if let s, self.window.screen != s { self.window.setFrame(self.windowedFrame.size.centered(in: s.visibleFrame), display: true) }
            self.window.toggleFullScreen(nil)
        }
    }

    /// Displays came or went: return home if home is back, otherwise stay reachable.
    func screensChanged() {
        guard !transitioning, afterExit == nil else { return }   // our own full-screen moves also announce screen changes
        if let home = NSScreen.with(key: preferredDisplay) {
            if window.screen?.key != home.key { move(to: home, fullScreen: preferredFullScreen, remember: false) }
            else if preferredFullScreen && !isFullScreen && !transitioning { window.toggleFullScreen(nil) }
        } else if window.screen == nil, let s = NSScreen.main {
            place(on: s, fullScreen: false)
        }
        updateTitle()
    }

    func updateVisibility() { rain.shown = window.occlusionState.contains(.visible); app.updateAwake() }
    private func updateTitle() { window.title = window.screen.map { "MatrixRain — \($0.localizedName)" } ?? "MatrixRain" }
    private func rememberFrame() { if !transitioning && !isFullScreen { windowedFrame = window.frame } }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ n: Notification) { app.lastActive = self; window.makeFirstResponder(input) }
    func windowDidMove(_ n: Notification) { rememberFrame() }
    func windowDidResize(_ n: Notification) { rememberFrame() }
    func windowDidEndLiveResize(_ n: Notification) { app.saveState() }
    func windowDidChangeOcclusionState(_ n: Notification) { updateVisibility() }

    func windowDidChangeScreen(_ n: Notification) {
        // A move while home is connected is the user's choice; a move while it is gone is macOS rescuing the window.
        if !transitioning, NSScreen.with(key: preferredDisplay) != nil, let k = window.screen?.key { preferredDisplay = k }
        updateTitle(); app.saveState()
    }

    func windowWillEnterFullScreen(_ n: Notification) { transitioning = true; idleTimer?.invalidate(); titlebar?.alphaValue = 1 }
    func windowWillExitFullScreen(_ n: Notification) { transitioning = true }
    func windowDidFailToEnterFullScreen(_ w: NSWindow) { transitioning = false }
    func windowDidFailToExitFullScreen(_ w: NSWindow) { transitioning = false }

    func windowDidEnterFullScreen(_ n: Notification) {
        transitioning = false; preferredFullScreen = true
        if let k = window.screen?.key { preferredDisplay = k }
        app.saveState(); app.updateAwake(); wake()
    }

    func windowDidExitFullScreen(_ n: Notification) {
        transitioning = false
        if let next = afterExit { afterExit = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: next) }   // let AppKit finish restoring the frame first
        else if NSScreen.with(key: preferredDisplay) != nil { preferredFullScreen = false }
        wake(); app.saveState(); app.updateAwake()
    }

    func windowWillClose(_ n: Notification) {
        idleTimer?.invalidate()
        rain.isPaused = true
        app.closed(self)
    }
}

/// Sits over the rain and owns all mouse and keyboard input.
final class InputView: NSView {
    weak var controller: RainController?
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseMoved(with e: NSEvent) { controller?.wake() }
    override func mouseEntered(with e: NSEvent) { controller?.wake() }
    override func mouseExited(with e: NSEvent) { controller?.mouseLeft() }
    override func mouseDown(with e: NSEvent) { controller?.click(e) }
    override func menu(for e: NSEvent) -> NSMenu? { controller?.app.controlsMenu(.context) }
    override func keyDown(with e: NSEvent) { if controller?.handleKey(e) != true { super.keyDown(with: e) } }
}

extension NSScreen {
    /// Stable across reconnects and rearrangement (unlike the display ID).
    var key: String {
        let id = (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        let serial = CGDisplaySerialNumber(id)
        return "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(serial == 0 ? localizedName : String(serial))"
    }
    static func with(key: String) -> NSScreen? { screens.first { $0.key == key } }
    static var underPointer: NSScreen? { screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } }
}

extension NSSize {
    func centered(in r: NSRect) -> NSRect {
        let k = min(1, r.width * 0.92 / width, r.height * 0.92 / height), w = width * k, h = height * k
        return NSRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h).integral
    }
}
