import SwiftUI

/// The text that sits over the rain: the typed greeting, the welcome / shortcuts card and the short labels for changes.
@MainActor final class Overlay: ObservableObject {
    @Published var text = ""
    @Published var typing = false
    @Published var card: String?
    @Published var toast: String?
    @Published var theme = Theme.phosphor
    @Published private(set) var lastCard = "welcome"
    @Published private(set) var lastToast = ""
    private var skipping = false, toastTask: Task<Void, Never>?

    func greet(_ lines: [String]) async {
        guard !typing, !lines.isEmpty else { return }
        typing = true; skipping = false
        for line in lines {
            text = ""; await wait(0.45)
            for ch in line where !skipping { text.append(ch); try? await Task.sleep(for: .milliseconds(Int.random(in: 55...140))) }
            await wait(1.8); if skipping { break }
        }
        typing = false; await wait(0.35)
    }
    func skip() { skipping = true }
    private func wait(_ s: Double) async { var t = 0.0; while t < s && !skipping { try? await Task.sleep(for: .milliseconds(40)); t += 0.04 } }

    func show(card kind: String?) { if let kind { lastCard = kind }; card = kind }
    func show(toast s: String) {
        lastToast = s; toast = s; toastTask?.cancel()
        toastTask = Task { try? await Task.sleep(for: .seconds(1.4)); if !Task.isCancelled { toast = nil } }
    }
}

struct OverlayView: View {
    @ObservedObject var m: Overlay
    private static let keys = [("Double-click", "Full screen"), ("Drag", "Move window"), ("Right-click", "All controls"), ("Space", "Pause"),
                               ("↑ ↓", "Speed"), ("← →", "Color"), ("G", "Glyphs"), ("+ −", "Glyph size"), ("⌘ ,", "Settings")]
    private func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight, design: .monospaced) }

    var body: some View {
        GeometryReader { g in
            let c = Color(nsColor: m.theme.color), h = Color(nsColor: NSColor(hex: m.theme.palette.head)), w = g.size.width
            ZStack {
                TimelineView(.periodic(from: .now, by: 0.53)) { t in      // greeting with a blinking block cursor
                    let on = Int(t.date.timeIntervalSinceReferenceDate / 0.53) % 2 == 0
                    (Text(m.text) + Text("█").foregroundStyle(on ? c : .clear))
                        .font(mono(min(38, max(15, w * 0.032)))).foregroundStyle(c).shadow(color: c.opacity(0.7), radius: 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.horizontal, w * 0.07).padding(.top, g.size.height * 0.07)
                }
                .opacity(m.typing ? 1 : 0)

                card(c, h, width: min(300, w - 48))
                    .opacity(m.card == nil ? 0 : 1).offset(y: m.card == nil ? 10 : 0)

                Text(m.lastToast).font(mono(13)).tracking(0.4).foregroundStyle(c).lineLimit(1)
                    .padding(.vertical, 6).padding(.horizontal, 14)
                    .background(RoundedRectangle(cornerRadius: 8).fill(.black.opacity(0.75)))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(c.opacity(0.3)))
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, max(28, g.size.height * 0.06))
                    .opacity(m.toast == nil ? 0 : 1).offset(y: m.toast == nil ? 6 : 0)
            }
        }
        .animation(.easeOut(duration: 0.35), value: m.typing)
        .animation(.easeOut(duration: 0.35), value: m.card)
        .animation(.easeOut(duration: 0.35), value: m.toast)
        .allowsHitTesting(false)
    }

    private func card(_ c: Color, _ h: Color, width: CGFloat) -> some View {
        let welcome = m.lastCard == "welcome"
        return VStack(alignment: .leading, spacing: 0) {
            Text(welcome ? "MATRIX RAIN" : "SHORTCUTS").font(mono(18, .semibold)).tracking(2.9).foregroundStyle(h).shadow(color: c.opacity(0.55), radius: 7)
            Text(welcome ? "Digital rain for any display" : "Right-click the rain for every control").opacity(0.6).padding(.top, 3).padding(.bottom, 16)
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 5) {
                ForEach(Self.keys, id: \.0) { k, v in GridRow { Text(k).foregroundStyle(h); Text(v).opacity(0.72) } }
            }
            Rectangle().fill(c.opacity(0.18)).frame(height: 1).padding(.top, 16)
            Text(welcome ? "Click or press any key to begin" : "In full screen, point at the top edge for the menu bar").font(mono(12)).opacity(0.55).padding(.top, 11)
        }
        .font(mono(13)).foregroundStyle(c)
        .padding(EdgeInsets(top: 22, leading: 24, bottom: 15, trailing: 24))
        .frame(width: width, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(.black.opacity(0.8)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(c.opacity(0.28)))
    }
}
