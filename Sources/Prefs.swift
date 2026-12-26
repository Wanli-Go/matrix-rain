import Cocoa
import SwiftUI
import ServiceManagement

protocol Cycling: CaseIterable, Equatable where AllCases == [Self] {}
extension Cycling { func cycled(_ d: Int) -> Self { let a = Self.allCases; return a[(a.firstIndex(of: self)! + d + a.count) % a.count] } }

enum Theme: String, Cycling, Identifiable {
    case phosphor, amber, ice, ember, violet, ghost
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var color: NSColor { NSColor(hex: palette.bright) }
    var palette: (head: UInt32, bright: UInt32, dark: UInt32) {
        switch self {
        case .phosphor: (0xf2fff5, 0x3dff7f, 0x02301a)
        case .amber: (0xfff8ea, 0xffb547, 0x341a00)
        case .ice: (0xeffcff, 0x5cdcff, 0x02283a)
        case .ember: (0xfff1ec, 0xff5a3a, 0x330600)
        case .violet: (0xf8f1ff, 0xb47cff, 0x1d063c)
        case .ghost: (0xffffff, 0xc8d1da, 0x1b1f24)
        }
    }
}

/// Glyph sets blend; Binary stands alone. At least one set is always on.
enum GlyphSet: String, CaseIterable, Identifiable {
    case katakana, hanzi, numbers, punctuation, binary
    static let standard: [GlyphSet] = [.katakana, .numbers, .punctuation]
    static let cycle: [[GlyphSet]] = [standard, [.hanzi, .numbers, .punctuation], [.katakana, .hanzi, .numbers, .punctuation], [.binary]]
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var weight: Double { [.katakana: 36, .hanzi: 40, .numbers: 10, .punctuation: 12, .binary: 1][self]! }   // share of picks when blended
    var chars: String {
        switch self {
        case .katakana: "ｦｱｳｴｵｶｷｹｺｻｼｽｾｿﾀﾂﾃﾅﾆﾇﾈﾊﾋﾎﾏﾐﾑﾒﾓﾔﾕﾗﾘﾜ"
        case .numbers: "0123456789"
        case .punctuation: ":.\"=*+-<>¦|_"
        case .binary: "01"
        case .hanzi: "的一是不了人我在有他这中大来上国个到说们为子和你地出道也时年得就那要下以生会自着去之过家学对可她里后小么心多天而能好都然没日于起还发成事只作当想看文无开手十用主行方又如前所本见经头面公同三已老从动两长知民样现分将外但身些与高意进把法此实回二理美点月明其种声全工己话儿者向情部正名定女问力机给等几很业最间新什打便位因重被走电四第门相次东政海口使教西再平真听世气信北少关并内加化由却代军产入先山五太水万市眼体别处总才场师书比住员九笑性通目华报立马命张活难神数件安表原车白应路期叫死常提感金何更反合放做系计或司利受光王果亲界及今京务制解各任至清物台象记边共风战干接它许八特觉望直服毛林题建南度统色字请交爱让认算论百吃义科怎元社术结六功指思非流每青管夫连远资队跟带花快条院变联言权往展该领传近留红治决周保达办运武半候七必城父强步完革深区即求品士转量空甚众技轻程告江语英基派满式李息写呢识极令黄德收脸钱党倒未持取设始版双历越史商千片容研像找友孩站广改议形委早房音火际则首单据导影失拿网香似斯专石若兵弟谁校读志飞观争究包组造落视济喜离虽坐集编宝谈府拉黑且随格尽剑讲布杀微怕母调局根曾准团段终乐切级克精哪官示冷域永雨云雪霜雷龙凤梦灵魂星辰洋森暗夜昼码络芯阵列序境虚幻镜速波频谱缘劫禅玄鬼仙侠魔刃锋烈焰冰霞雾霆桂竹松梅兰菊莲泉溪河湖岩峰谷野荒漠沙尘烟灯烛钟鼎玉珠翠银铁铜钢锁钥窗墙塔楼阁殿宫池桥途径"
        }
    }

    static func parse(_ s: String) -> [GlyphSet] { let a = allCases.filter(Set(s.split(separator: ",").compactMap { GlyphSet(rawValue: String($0)) }).contains); return a.isEmpty ? standard : a }
    static func raw(_ a: [GlyphSet]) -> String { a.map(\.rawValue).joined(separator: ",") }
    static func label(_ a: [GlyphSet]) -> String { a == standard ? "Default" : "Custom" }
    static func names(_ a: [GlyphSet]) -> String { a == standard ? "Default glyphs" : a.map(\.title).joined(separator: " + ") }
    static func toggling(_ g: GlyphSet, in a: [GlyphSet]) -> [GlyphSet] {
        var s = Set(a)
        if s.contains(g) { s.remove(g) } else if g == .binary { s = [.binary] } else { s.remove(.binary); s.insert(g) }
        return s.isEmpty ? a : allCases.filter(s.contains)
    }
}

enum IconPlacement: String, CaseIterable, Identifiable {
    case both, dock, menuBar
    var id: String { rawValue }
    var title: String { [.both: "Dock and menu bar", .dock: "Dock only", .menuBar: "Menu bar only"][self]! }
}

enum Greeting: String, CaseIterable, Identifiable {
    case neo, trace, pill, spoon, signal, shuffle, custom
    static let presets: [Greeting] = [.neo, .trace, .pill, .spoon, .signal]
    var id: String { rawValue }
    var title: String {
        [.neo: "Wake up, Neo", .trace: "Trace program", .pill: "Red pill", .spoon: "There is no spoon",
         .signal: "The signal", .shuffle: "Shuffle", .custom: "Custom"][self]!
    }
    var lines: [String] {
        switch self {
        case .neo: ["Wake up, Neo...", "The Matrix has you...", "Follow the white rabbit.", "Knock, knock, Neo."]
        case .trace: ["Call trans opt: received. 2-19-98 13:24:18 REC:Log>", "Trace program: running"]
        case .pill: ["This is your last chance.", "After this, there is no turning back.", "You take the red pill...", "I show you how deep the rabbit hole goes."]
        case .spoon: ["Do not try and bend the spoon.", "That's impossible.", "Only try to realize the truth.", "There is no spoon."]
        case .signal: ["Connection established...", "The signal is everywhere.", "Look closer."]
        case .shuffle: Self.presets.randomElement()!.lines
        case .custom: (Pref.d.string(forKey: "greetingText") ?? "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }
    }
}

enum AwakeMode: String, CaseIterable, Identifiable {
    case off, fullScreen, open
    var id: String { rawValue }
    var title: String { [.off: "Never", .fullScreen: "While rain is full screen", .open: "While MatrixRain is open"][self]! }
    var menuTitle: String { [.off: "Off", .fullScreen: "While Full Screen", .open: "While MatrixRain Is Open"][self]! }
    var note: String {
        [.off: "Your Mac and its displays sleep on their usual schedule.",
         .fullScreen: "Displays stay on while rain fills a screen, and sleep as usual otherwise.",
         .open: "Your Mac and its displays stay awake until you quit MatrixRain, even with no rain showing. The menu bar icon turns solid while this is on."][self]!
    }
}

/// All settings live in UserDefaults; the app watches it and pushes changes to every window live.
enum Pref {
    static let d = UserDefaults.standard
    static let look: [String: Any] = ["theme": "phosphor", "glyphs": GlyphSet.raw(GlyphSet.standard), "speed": 1.0, "density": 1.0, "size": 1.0, "glow": 1.0, "depth": true]
    static let speeds = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 2.5, 3], sizes = [0.6, 0.7, 0.8, 0.9, 1, 1.15, 1.3, 1.5, 1.8]

    static func register() {
        if d.object(forKey: "keepAwake") as? Bool == false { d.set("off", forKey: "awake") }   // 1.0 had an on/off toggle
        d.removeObject(forKey: "keepAwake")
        if ["katakana", "hex"].contains(d.string(forKey: "glyphs")) { d.removeObject(forKey: "glyphs") }   // 1.0's single sets; old Katakana included digits and symbols
        d.register(defaults: look.merging(["greeting": true, "greetingPreset": "neo", "greetingText": "", "awake": "fullScreen", "icon": "both", "hdr": false]) { a, _ in a })
    }
    static func resetLook() { look.keys.forEach(d.removeObject) }

    static var theme: Theme { get { Theme(rawValue: d.string(forKey: "theme") ?? "") ?? .phosphor } set { d.set(newValue.rawValue, forKey: "theme") } }
    static var glyphs: [GlyphSet] { get { GlyphSet.parse(d.string(forKey: "glyphs") ?? "") } set { d.set(GlyphSet.raw(newValue), forKey: "glyphs") } }
    static var icon: IconPlacement { IconPlacement(rawValue: d.string(forKey: "icon") ?? "") ?? .both }
    static var awake: AwakeMode { get { AwakeMode(rawValue: d.string(forKey: "awake") ?? "") ?? .fullScreen } set { d.set(newValue.rawValue, forKey: "awake") } }
    static var welcomed: Bool { d.bool(forKey: "welcomed") }
    static var greeting: Greeting { Greeting(rawValue: d.string(forKey: "greetingPreset") ?? "") ?? .neo }
    static var greetingLines: [String] { d.bool(forKey: "greeting") ? greeting.lines : [] }
    static var windows: [WindowState] {
        get { d.data(forKey: "windows").flatMap { try? JSONDecoder().decode([WindowState].self, from: $0) } ?? [] }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "windows") }
    }
    static var rain: RainSettings {
        RainSettings(theme: theme, glyphs: glyphs, speed: d.double(forKey: "speed"), density: d.double(forKey: "density"),
                     size: d.double(forKey: "size"), glow: d.double(forKey: "glow"), depth: d.bool(forKey: "depth"), hdr: d.bool(forKey: "hdr"))
    }
    static func times(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...2))) + "×" }
    static func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
}

struct SettingsView: View {
    @AppStorage("theme") private var theme = Theme.phosphor
    @AppStorage("glyphs") private var glyphsRaw = GlyphSet.raw(GlyphSet.standard)
    @AppStorage("speed") private var speed = 1.0
    @AppStorage("density") private var density = 1.0
    @AppStorage("size") private var size = 1.0
    @AppStorage("glow") private var glow = 1.0
    @AppStorage("depth") private var depth = true
    @AppStorage("hdr") private var hdr = false
    @AppStorage("greeting") private var greeting = true
    @AppStorage("greetingPreset") private var preset = Greeting.neo
    @AppStorage("greetingText") private var greetingText = ""
    @AppStorage("awake") private var awake = AwakeMode.fullScreen
    @AppStorage("icon") private var icon = IconPlacement.both
    @State private var login = SMAppService.mainApp.status
    @State private var loginError: String?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Look") {
                    LabeledContent("Color") {
                        HStack(spacing: 8) {
                            ForEach(Theme.allCases) { t in
                                Button { theme = t } label: {
                                    Circle().fill(Color(nsColor: t.color)).frame(width: 16, height: 16).padding(3)
                                        .overlay(Circle().strokeBorder(Color.primary.opacity(theme == t ? 0.75 : 0), lineWidth: 1.5))
                                }
                                .buttonStyle(.plain).focusEffectDisabled().help(t.title).accessibilityLabel(t.title)
                            }
                        }
                    }
                    LabeledContent("Glyphs") {
                        let sets = GlyphSet.parse(glyphsRaw)
                        Menu(GlyphSet.label(sets)) {
                            ForEach(GlyphSet.allCases) { g in
                                if g == .binary { Divider() }
                                Toggle(g.title, isOn: Binding(get: { sets.contains(g) }, set: { _ in glyphsRaw = GlyphSet.raw(GlyphSet.toggling(g, in: sets)) }))
                            }
                            Divider()
                            Button("Restore Default") { glyphsRaw = GlyphSet.raw(GlyphSet.standard) }.disabled(sets == GlyphSet.standard)
                        }
                        .fixedSize().help(sets.map(\.title).joined(separator: ", "))
                    }
                    row("Glyph size", $size, 0.6...1.8, Pref.percent(size))
                    row("Glow", $glow, 0...1.5, glow < 0.01 ? "Off" : Pref.percent(glow))
                    Toggle(isOn: $hdr) {
                        Text("HDR highlights")
                        Text(hdrAvailable ? "Lead glyphs and their glow shine brighter than white." : "Needs an HDR display, such as a Studio Display XDR or a MacBook Pro screen.")
                    }
                    .disabled(!hdrAvailable)
                }
                Section("Motion") {
                    row("Speed", $speed, 0.25...3, Pref.times(speed))
                    row("Density", $density, 0.3...2, Pref.percent(density))
                    Toggle("Depth layers", isOn: $depth)
                }
                Section {
                    Toggle("Open at login", isOn: loginBinding)
                    if login == .requiresApproval {
                        LabeledContent("Waiting for approval in Login Items") { Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() } }
                            .foregroundStyle(.secondary)
                    }
                    if let loginError { Text(loginError).foregroundStyle(.red) }
                    Toggle("Type a greeting when opening", isOn: $greeting)
                    if greeting {
                        LabeledContent("Lines") {
                            HStack {
                                Picker("Lines", selection: $preset) {
                                    ForEach(Greeting.presets) { Text($0.title).tag($0) }
                                    Divider()
                                    Text(Greeting.shuffle.title).tag(Greeting.shuffle)
                                    Text(Greeting.custom.title).tag(Greeting.custom)
                                }.labelsHidden().fixedSize()
                                Button("Play") { (NSApp.delegate as? AppDelegate)?.playGreeting(nil) }
                            }
                        }
                        switch preset {
                        case .custom:
                            TextField("Lines", text: $greetingText, prompt: Text("One message per line"), axis: .vertical)
                                .labelsHidden().lineLimit(3...6).font(.system(.body, design: .monospaced))
                        case .shuffle: Text("A different preset each time MatrixRain opens.").foregroundStyle(.secondary)
                        default: Text(preset.lines.joined(separator: "\n")).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                        }
                    }
                } header: { Text("Opening") } footer: {
                    Text("Windows reopen on the displays you left them on, and go back when a display is reconnected.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    Picker("Keep Mac awake", selection: $awake) { ForEach(AwakeMode.allCases) { Text($0.title).tag($0) } }
                    Picker("Show icon in", selection: $icon) { ForEach(IconPlacement.allCases) { Text($0.title).tag($0) } }
                } header: { Text("App") } footer: {
                    Text(awake.note).font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .onChange(of: preset) { old, new in      // start a custom greeting from the lines you were looking at
                if new == .custom, greetingText.isEmpty { greetingText = (old == .shuffle ? Greeting.neo : old).lines.joined(separator: "\n") }
            }
            HStack { Spacer(); Button("Restore Defaults") { Pref.resetLook() } }
                .padding(.horizontal, 20).padding(.bottom, 16)
        }
        .frame(width: 480, height: 900)
        .onAppear { login = SMAppService.mainApp.status }
    }

    private func row(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ text: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: 10) {
                Slider(value: value, in: range).frame(width: 200)
                Text(text).monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
            }
        }
    }

    private var loginBinding: Binding<Bool> {
        Binding(get: { login == .enabled || login == .requiresApproval }, set: { on in
            do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister(); loginError = nil }
            catch { loginError = error.localizedDescription }
            login = SMAppService.mainApp.status
        })
    }
}

enum Artwork {
    /// The app icon, drawn on the macOS icon grid (824 pt tile on a 1024 canvas).
    static func icon(_ px: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: px, height: px), flipped: true) { _ in
            let s = px / 1024, tile = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
            let shape = NSBezierPath(roundedRect: tile, xRadius: 185 * s, yRadius: 185 * s)
            NSGraphicsContext.saveGraphicsState()
            let drop = NSShadow(); drop.shadowColor = .black.withAlphaComponent(0.3); drop.shadowBlurRadius = 16 * s; drop.shadowOffset = NSSize(width: 0, height: -6 * s); drop.set()
            NSColor.black.setFill(); shape.fill()
            NSGraphicsContext.restoreGraphicsState()

            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            NSGradient(colors: [NSColor(hex: 0x0c2c17), .black])!.draw(in: shape, relativeCenterPosition: NSPoint(x: 0, y: 0.35))
            let kana = Array("ｱｶｻﾀﾅﾊﾏﾔﾗﾜｦｲｷｼﾁﾆﾋﾐﾘｳｸｽﾂﾇﾌﾑﾕﾙ")
            let bright = NSColor(hex: 0x3dff7f), deep = NSColor(hex: 0x06401d)
            let columns: [(x: CGFloat, size: CGFloat, head: CGFloat, len: Int, depth: CGFloat)] = [
                (190, 66, 540, 6, 0.5), (318, 104, 770, 7, 1), (452, 60, 420, 5, 0.42),
                (575, 104, 860, 8, 1), (712, 72, 650, 6, 0.55), (838, 96, 520, 5, 1)]
            for (c, col) in columns.enumerated() {
                let size = col.size * s, font = NSFont(name: "HiraginoSans-W6", size: size) ?? .boldSystemFont(ofSize: size)
                for k in 0..<col.len {
                    let t = CGFloat(k) / CGFloat(col.len)
                    let color = k == 0 ? NSColor(hex: 0xf0fff4) : k == 1 ? NSColor(hex: 0xa8ffc6) : bright.blended(withFraction: t * 0.7, of: deep)!
                    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color.withAlphaComponent((k == 0 ? 1 : pow(1 - t, 1.3)) * col.depth)]
                    let g = String(kana[(c * 7 + k * 5) % kana.count]) as NSString, sz = g.size(withAttributes: attrs)
                    NSGraphicsContext.saveGraphicsState()
                    if k == 0 { let glow = NSShadow(); glow.shadowColor = bright.withAlphaComponent(0.9 * col.depth); glow.shadowBlurRadius = 34 * s; glow.set() }
                    let tr = NSAffineTransform(); tr.translateX(by: col.x * s, yBy: col.head * s - CGFloat(k) * size * 1.06); tr.scaleX(by: -1, yBy: 1); tr.concat()
                    g.draw(at: NSPoint(x: -sz.width / 2, y: -sz.height / 2), withAttributes: attrs)
                    NSGraphicsContext.restoreGraphicsState()
                }
            }
            NSGraphicsContext.restoreGraphicsState()
            NSColor.white.withAlphaComponent(0.09).setStroke(); shape.lineWidth = 2 * s; shape.stroke()
            return true
        }
    }

    /// Three short falling trails, as a template image for the menu bar; solid while keeping the Mac awake.
    static let statusIcon = status(alphas: [0.3, 0.6, 1]), statusIconAwake = status(alphas: [0.75, 0.9, 1])
    private static func status(alphas: [CGFloat]) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            for (x, top) in [(3.4, 2.0), (8.0, 5.5), (12.6, 0.5)] as [(CGFloat, CGFloat)] {
                for k in 0..<3 {
                    NSColor.black.withAlphaComponent(alphas[k]).setFill()
                    NSBezierPath(roundedRect: NSRect(x: x, y: top + CGFloat(k) * 4.1, width: 2.2, height: 3.1), xRadius: 1.1, yRadius: 1.1).fill()
                }
            }
            return true
        }
        img.isTemplate = true
        return img
    }

    static func swatch(_ c: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { r in c.setFill(); NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1)).fill(); return true }
    }

    static func writeIconset(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for p in [16, 32, 128, 256, 512] { for k in [1, 2] {
            let px = p * k
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            icon(CGFloat(px)).draw(in: NSRect(x: 0, y: 0, width: px, height: px))
            NSGraphicsContext.restoreGraphicsState()
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("icon_\(p)x\(p)\(k == 2 ? "@2x" : "").png"))
        } }
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }
}
