import Cocoa
import SwiftUI

struct WindowState: Codable { var display: String; var fullScreen: Bool; var frame: CGRect }

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    enum MenuKind { case context, status, dock }

    private(set) var rains: [RainController] = []
    weak var lastActive: RainController?
    private(set) var paused = false
    private var statusItem: NSStatusItem?
    private let statusMenu = NSMenu()
    private var settingsWindow: NSWindow?
    private var awake: NSObjectProtocol?
    private var awakeMode = AwakeMode.off
    private var pushed = RainSettings()
    private var layout = "", pendingScreens: DispatchWorkItem?

    /// The window a menu command or shortcut acts on.
    var target: RainController? { rains.first { $0.window.isKeyWindow } ?? lastActive ?? rains.first }

    // MARK: Lifecycle

    func applicationWillFinishLaunching(_ n: Notification) { Pref.register(); applyIconPlacement() }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.mainMenu = mainMenu()
        pushed = Pref.rain
        layout = Self.layout
        restore()
        NSApp.activate()                         // menu-bar-only launches are not activated by macOS; keys should reach the rain
        let nc = NotificationCenter.default, ws = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(prefsChanged), name: UserDefaults.didChangeNotification, object: nil)
        nc.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        ws.addObserver(self, selector: #selector(displaysSlept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(displaysWoke), name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply { saveState(); return .terminateNow }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { statusItem == nil }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if rains.isEmpty { restore() } else if !hasVisibleWindows { target?.window.makeKeyAndOrderFront(nil) }
        return false
    }
    func applicationDockMenu(_ s: NSApplication) -> NSMenu? { controlsMenu(.dock) }

    /// Reopen every window where it was left, or a first window on the display in use.
    func restore() {
        let saved = Pref.windows, greeting = Pref.welcomed ? Pref.greetingLines : []
        if saved.isEmpty { open(nil, startup: Startup(welcome: !Pref.welcomed, greeting: greeting)) }
        else { saved.forEach { open($0, startup: Startup(greeting: greeting)) } }
    }

    @discardableResult
    func open(_ st: WindowState?, startup: Startup = Startup()) -> RainController {
        let home = st.flatMap { NSScreen.with(key: $0.display) }
        let screen = home ?? NSScreen.main ?? NSScreen.screens[0]
        var frame = st?.frame ?? RainController.defaultFrame(on: screen)
        if home == nil || !screen.visibleFrame.intersects(frame) { frame = frame.size.centered(in: screen.visibleFrame) }
        let c = RainController(app: self, frame: frame, display: st?.display ?? screen.key, fullScreen: st?.fullScreen ?? false, startup: startup)
        rains.append(c)
        c.window.makeKeyAndOrderFront(nil)
        if c.preferredFullScreen && home != nil { c.enterFullScreenSoon() }
        saveState()
        return c
    }

    func closed(_ c: RainController) {
        let wasLast = rains.count == 1
        rains.removeAll { $0 === c }
        if !wasLast { saveState() }            // closing the last window keeps its place for next time
        updateAwake()
    }

    func saveState() { if !rains.isEmpty { Pref.windows = rains.map(\.state) } }

    @objc private func prefsChanged() {
        let s = Pref.rain
        if s != pushed { pushed = s; rains.forEach { $0.apply(s) } }
        applyIconPlacement(); updateAwake()
    }
    /// macOS posts this for HDR headroom changes too (Spotlight opening, auto-brightness), many times a minute with HDR on.
    /// Only a real change in which displays are connected, or how they are arranged, should move windows.
    @objc private func screensChanged() {
        pendingScreens?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, Self.layout != self.layout else { return }
            self.layout = Self.layout
            self.rains.forEach { $0.screensChanged() }
        }
        pendingScreens = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }
    private static var layout: String { NSScreen.screens.map { "\($0.key) \(NSStringFromRect($0.frame))" }.joined(separator: "|") }
    @objc private func displaysSlept() { rains.forEach { $0.setVisible(false) } }
    @objc private func displaysWoke() { rains.forEach { $0.updateVisibility() } }

    private func applyIconPlacement() {
        let p = Pref.icon, policy: NSApplication.ActivationPolicy = p == .menuBar ? .accessory : .regular
        if NSApp.activationPolicy() != policy {
            let wasActive = NSApp.isActive, settings = settingsWindow?.isKeyWindow == true ? settingsWindow : nil
            NSApp.setActivationPolicy(policy)
            // Dropping the Dock icon deactivates the app; without Dock or ⌘Tab its windows would be stranded behind others.
            if policy == .accessory, wasActive {
                DispatchQueue.main.async { self.showRain(nil); settings?.makeKeyAndOrderFront(nil) }
            }
        }
        if p == .dock, let s = statusItem { NSStatusBar.system.removeStatusItem(s); statusItem = nil }
        if p != .dock, statusItem == nil {
            let s = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            s.autosaveName = "MatrixRain"
            s.button?.image = awake == nil ? Artwork.statusIcon : Artwork.statusIconAwake
            s.button?.toolTip = "MatrixRain"
            statusMenu.delegate = self
            s.menu = statusMenu
            statusItem = s
        }
    }

    /// Keep Awake: off, only while rain shows full screen, or for as long as the app runs (caffeinate-style).
    func updateAwake() {
        let showing = !paused && rains.contains { $0.isFullScreen && $0.window.occlusionState.contains(.visible) }
        let mode = Pref.awake, want = mode == .open || (mode == .fullScreen && showing)
        if let a = awake, !want || awakeMode != mode { ProcessInfo.processInfo.endActivity(a); awake = nil }
        if want, awake == nil {
            awake = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: mode == .open ? "Keep Awake is on" : "Showing rain full screen")
            awakeMode = mode
        }
        statusItem?.button?.image = want ? Artwork.statusIconAwake : Artwork.statusIcon
        statusItem?.button?.toolTip = want ? "MatrixRain — keeping your Mac awake" : "MatrixRain"
    }

    @objc func pickAwake(_ s: NSMenuItem) {
        guard let m = (s.representedObject as? String).flatMap(AwakeMode.init) else { return }
        Pref.awake = m
        target?.toast(m == .off ? "Keep Awake off" : "Keep Awake " + m.title.prefix(1).lowercased() + m.title.dropFirst())
    }

    @objc func toggleHDR(_ s: Any?) {
        UserDefaults.standard.set(!Pref.rain.hdr, forKey: "hdr")
        target?.toast(Pref.rain.hdr ? "HDR highlights on" : "HDR highlights off")
    }

    @objc func playGreeting(_ s: Any?) {
        let t = target ?? open(nil)
        t.window.makeKeyAndOrderFront(nil)
        t.greet(Pref.greeting.lines)
    }

    // MARK: Commands

    @objc func newWindow(_ s: Any?) {
        let from = target?.window, c = open(nil)
        if let f = from, !f.styleMask.contains(.fullScreen), f.screen == c.window.screen {
            c.window.setFrameTopLeftPoint(NSPoint(x: f.frame.minX + 28, y: f.frame.maxY - 28))
        }
    }

    @objc func openRain(_ s: Any?) { if rains.isEmpty { restore() }; NSApp.activate() }

    /// The way back to the rain when there is no Dock icon: bring every window forward, un-minimizing as needed.
    @objc func showRain(_ s: Any?) {
        NSApp.activate(ignoringOtherApps: true)  // an explicit request; cooperative activate() can be refused from the menu bar
        rains.forEach { $0.window.isMiniaturized ? $0.window.deminiaturize(nil) : $0.window.orderFront(nil) }
        target?.window.makeKeyAndOrderFront(nil)
    }

    @objc func showSettings(_ s: Any?) {
        let w = settingsWindow ?? {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView()))
            w.title = "MatrixRain Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]   // opens over full-screen rain, no Space switch
            w.setContentSize(w.contentViewController!.view.fittingSize)
            settingsWindow = w
            return w
        }()
        if !w.isVisible, let screen = NSScreen.underPointer { w.setFrameOrigin(w.frame.size.centered(in: screen.visibleFrame).origin) }
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
    }

    @objc func togglePause(_ s: Any?) {
        paused.toggle()
        rains.forEach { $0.rain.held = paused }
        target?.toast(paused ? "Paused" : "Playing")
        updateAwake()
    }

    @objc func pickTheme(_ s: NSMenuItem) { if let t = (s.representedObject as? String).flatMap(Theme.init) { setTheme(t) } }
    func cycleTheme(_ d: Int) { setTheme(Pref.theme.cycled(d)) }
    private func setTheme(_ t: Theme) { Pref.theme = t; target?.toast(t.title) }

    @objc func pickGlyphs(_ s: NSMenuItem) { if let g = (s.representedObject as? String).flatMap(GlyphSet.init) { setGlyphs(GlyphSet.toggling(g, in: Pref.glyphs)) } }
    @objc func defaultGlyphs(_ s: Any?) { setGlyphs(GlyphSet.standard) }
    func cycleGlyphs() { let c = GlyphSet.cycle; setGlyphs(c[((c.firstIndex(of: Pref.glyphs) ?? -1) + 1) % c.count]) }
    private func setGlyphs(_ g: [GlyphSet]) { Pref.glyphs = g; target?.toast(GlyphSet.names(g)) }

    @objc func faster(_ s: Any?) { nudge("speed", Pref.speeds, 1) { "Speed \(Pref.times($0))" } }
    @objc func slower(_ s: Any?) { nudge("speed", Pref.speeds, -1) { "Speed \(Pref.times($0))" } }
    @objc func normalSpeed(_ s: Any?) { UserDefaults.standard.set(1.0, forKey: "speed"); target?.toast("Speed 1×") }
    @objc func larger(_ s: Any?) { nudge("size", Pref.sizes, 1) { "Glyph size \(Pref.percent($0))" } }
    @objc func smaller(_ s: Any?) { nudge("size", Pref.sizes, -1) { "Glyph size \(Pref.percent($0))" } }

    private func nudge(_ key: String, _ steps: [Double], _ dir: Int, _ label: (Double) -> String) {
        let v = UserDefaults.standard.double(forKey: key)
        let n = dir > 0 ? steps.first { $0 > v + 0.001 } ?? steps.last! : steps.last { $0 < v - 0.001 } ?? steps.first!
        UserDefaults.standard.set(n, forKey: key)
        target?.toast(label(n))
    }

    @objc func moveToDisplay(_ s: NSMenuItem) {
        guard let t = target, let key = s.representedObject as? String, let screen = NSScreen.with(key: key) else { return }
        focus(t)
        t.move(to: screen, fullScreen: t.isFullScreen)
    }

    @objc func toggleFull(_ s: Any?) { if let t = target { focus(t); t.window.toggleFullScreen(nil) } }

    /// macOS ignores full-screen changes for an inactive app's windows, and the menu bar icon doesn't activate the app.
    private func focus(_ t: RainController) {
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        t.window.makeKeyAndOrderFront(nil)
    }

    @objc func showShortcuts(_ s: Any?) {
        let t = target ?? open(nil)
        NSApp.activate(); t.window.makeKeyAndOrderFront(nil); t.showCard("help")
    }

    @objc func about(_ s: Any?) {
        let p = NSMutableParagraphStyle(); p.alignment = .center
        let credits = NSAttributedString(string: "Digital rain for any display.\nDouble-click for full screen, right-click for controls.",
                                         attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: p])
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    // MARK: Menus

    private func item(_ title: String, _ action: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command, tag: String? = nil) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.keyEquivalentModifierMask = mods; i.representedObject = tag
        return i
    }
    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let m = NSMenu(title: title), i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        items.forEach(m.addItem); i.submenu = m
        return i
    }
    private var themeItems: [NSMenuItem] {
        Theme.allCases.enumerated().map { n, t in
            let i = item(t.title, #selector(pickTheme), "\(n + 1)", tag: t.rawValue); i.image = Artwork.swatch(t.color); return i
        }
    }
    private var awakeMenu: NSMenuItem { submenu("Keep Awake", AwakeMode.allCases.map { item($0.menuTitle, #selector(pickAwake), tag: $0.rawValue) }) }
    private var glyphItems: [NSMenuItem] {
        GlyphSet.allCases.flatMap { $0 == .binary ? [.separator(), item($0.title, #selector(pickGlyphs), tag: $0.rawValue)] : [item($0.title, #selector(pickGlyphs), tag: $0.rawValue)] }
            + [.separator(), item("Restore Default", #selector(defaultGlyphs))]
    }

    private func mainMenu() -> NSMenu {
        let up = String(UnicodeScalar(UInt16(NSUpArrowFunctionKey))!), down = String(UnicodeScalar(UInt16(NSDownArrowFunctionKey))!)
        let menu = NSMenu()
        menu.addItem(submenu("MatrixRain", [
            item("About MatrixRain", #selector(about)), .separator(),
            item("Settings…", #selector(showSettings), ","), .separator(),
            item("Hide MatrixRain", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))), .separator(),
            item("Quit MatrixRain", #selector(NSApplication.terminate(_:)), "q")]))
        menu.addItem(submenu("File", [item("New Window", #selector(newWindow), "n"), .separator(), item("Close Window", #selector(NSWindow.performClose(_:)), "w")]))
        menu.addItem(submenu("View", [
            item("Pause", #selector(togglePause)), .separator(),
            item("Faster", #selector(faster), up), item("Slower", #selector(slower), down), item("Normal Speed", #selector(normalSpeed), "0"), .separator(),
            item("Larger Glyphs", #selector(larger), "+"), item("Smaller Glyphs", #selector(smaller), "-"), .separator(),
            submenu("Color", themeItems), submenu("Glyphs", glyphItems), .separator(),
            item("HDR Highlights", #selector(toggleHDR)), item("Play Greeting", #selector(playGreeting)), awakeMenu, .separator(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])]))
        let window = submenu("Window", [   // macOS adds Move to <display>, Fill, Center and tiling here itself
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"), item("Zoom", #selector(NSWindow.performZoom(_:))), .separator(),
            item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:)))])
        menu.addItem(window); NSApp.windowsMenu = window.submenu
        let help = submenu("Help", [item("MatrixRain Shortcuts", #selector(showShortcuts), "/")])
        menu.addItem(help); NSApp.helpMenu = help.submenu
        return menu
    }

    private func fillDisplays(_ m: NSMenu, fullScreenItem: Bool) {
        m.removeAllItems()
        NSScreen.screens.forEach { m.addItem(item($0.localizedName, #selector(moveToDisplay), tag: $0.key)) }
        if fullScreenItem { m.addItem(.separator()); m.addItem(item("Full Screen", #selector(toggleFull), "f", [.command, .control])) }
    }

    /// One set of controls, shared by the right-click menu, the menu bar icon and the Dock icon.
    func controlsMenu(_ kind: MenuKind) -> NSMenu { let m = NSMenu(); fillControls(m, kind); return m }

    private func fillControls(_ m: NSMenu, _ kind: MenuKind) {
        m.removeAllItems()
        if rains.isEmpty {
            m.addItem(item("Open MatrixRain", #selector(openRain)))
        } else {
            if kind == .status { m.addItem(item("Show Rain", #selector(showRain))); m.addItem(.separator()) }
            m.addItem(item("Pause", #selector(togglePause), kind == .dock ? "" : " ", []))
            m.addItem(submenu("Color", themeItems))
            m.addItem(submenu("Glyphs", glyphItems))
            m.addItem(.separator())
            let d = NSMenuItem(title: "Display", action: nil, keyEquivalent: ""), dm = NSMenu(title: "Display")
            fillDisplays(dm, fullScreenItem: true); d.submenu = dm; m.addItem(d)
            m.addItem(item("Play Greeting", #selector(playGreeting)))
        }
        m.addItem(awakeMenu)
        m.addItem(.separator())
        if kind == .context { m.addItem(item("Shortcuts", #selector(showShortcuts), "?", [])) }
        m.addItem(item("New Window", #selector(newWindow), "n"))
        if kind != .dock { m.addItem(item("Settings…", #selector(showSettings), ",")) }
        if kind == .status { m.addItem(.separator()); m.addItem(item("Quit MatrixRain", #selector(NSApplication.terminate(_:)), "q")) }
    }

    func menuNeedsUpdate(_ m: NSMenu) { if m === statusMenu { fillControls(m, .status) } }

    func validateMenuItem(_ i: NSMenuItem) -> Bool {
        let tag = i.representedObject as? String
        switch i.action {
        case #selector(togglePause): i.title = paused ? "Resume" : "Pause"; return !rains.isEmpty
        case #selector(pickTheme): i.state = tag == Pref.theme.rawValue ? .on : .off
        case #selector(pickGlyphs): i.state = Pref.glyphs.contains { $0.rawValue == tag } ? .on : .off
        case #selector(defaultGlyphs): return Pref.glyphs != GlyphSet.standard
        case #selector(pickAwake): i.state = tag == Pref.awake.rawValue ? .on : .off
        case #selector(toggleHDR): i.state = Pref.rain.hdr ? .on : .off; return hdrAvailable
        case #selector(moveToDisplay): i.state = target?.window.screen?.key == tag ? .on : .off; return target != nil
        case #selector(toggleFull): i.state = target?.isFullScreen == true ? .on : .off; return target != nil
        default: break
        }
        return true
    }
}
