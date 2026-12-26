import Cocoa
import MetalKit
import MetalPerformanceShaders
import CoreImage

struct RainSettings: Equatable {
    var theme = Theme.phosphor, glyphs = GlyphSet.standard
    var speed = 1.0, density = 1.0, size = 1.0, glow = 1.0, depth = true, hdr = false
}

private struct LayerConfig { let size: Double, speed: ClosedRange<Double>, len: ClosedRange<Double>, alpha: Double, extra: Double, blur: Double }
private let deepLayers = [   // far → near; size in points, speed in rows per second
    LayerConfig(size: 13, speed: 7...14, len: 16...38, alpha: 0.32, extra: 0.7, blur: 1.5),
    LayerConfig(size: 19, speed: 8...17, len: 12...30, alpha: 0.62, extra: 0.45, blur: 0.5),
    LayerConfig(size: 29, speed: 9...21, len: 9...24, alpha: 1, extra: 0.25, blur: 0)]
private let flatLayers = [LayerConfig(size: 22, speed: 8...18, len: 10...28, alpha: 1, extra: 0.45, blur: 0)]

private struct Instance { var pos, size: SIMD2<Float>; var uv, color: SIMD4<Float> }   // matches Shaders.metal
private struct Drop { var y = 0.0, v = 0.0, last = 0, len = 0, u = Double.random(in: 0..<1), on = true }
private func rnd(_ r: ClosedRange<Double>) -> Double { r.lowerBound + Double.random(in: 0..<1) * (r.upperBound - r.lowerBound) }
private func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, t: Float) -> SIMD3<Float> { a + (b - a) * t }

/// The glyphs in play; each set gets a fixed share of the picks, so a big set doesn't drown the small ones blended with it.
private struct Alphabet {
    private(set) var chars: [Character] = []
    private var spans: [(from: Int, count: Int, weight: Double)] = [], total = 0.0
    init(_ sets: [GlyphSet]) {
        for s in sets { let c = Array(s.chars); spans.append((chars.count, c.count, s.weight)); chars += c; total += s.weight }
    }
    func pick() -> UInt16 {
        var r = Double.random(in: 0..<total)
        for s in spans { r -= s.weight; if r < 0 { return UInt16(s.from + Int.random(in: 0..<s.count)) } }
        return 0
    }
}

private final class Layer {
    let cfg: LayerConfig, ch: Int, cw: Int, cols: Int, rows: Int
    var grid: [UInt16], drops: [[Drop]] = [], atlas: MTLTexture?, uv: [SIMD4<Float>] = []
    init(_ cfg: LayerConfig, ch: Int, cw: Int, width: Int, height: Int, alphabet: Alphabet) {
        self.cfg = cfg; self.ch = ch; self.cw = cw
        cols = (width + cw - 1) / cw; rows = (height + ch - 1) / ch + 1
        grid = (0..<cols * rows).map { _ in alphabet.pick() }
    }
}

/// The rain, drawn with Metal: three depth layers of glyphs from a per-layer atlas, head glows, bloom and vignette.
/// With HDR on (and a display that has the headroom) lead glyphs and their glow go brighter than white.
final class RainView: MTKView, MTKViewDelegate {
    var settings = RainSettings() { didSet { if settings != oldValue { changed(from: oldValue) } } }
    var held = false { didSet { refresh() } }          // the user paused
    var shown = true { didSet { refresh() } }
    var started = false { didSet { refresh() } }
    var dimmed = false { didSet { refresh() } }          // a greeting typed over running rain

    private let queue: MTLCommandQueue, glyphPipe: MTLRenderPipelineState, compositePipe: MTLRenderPipelineState
    private let ci = CIContext(options: [.useSoftwareRenderer: false])
    private var alphabet = Alphabet(GlyphSet.standard), layers: [Layer] = [], dirty = true
    private var palette: (head: SIMD3<Float>, near: SIMD3<Float>, bright: SIMD3<Float>, dark: SIMD3<Float>, lit: SIMD3<Float>) = (.one, .one, .one, .one, .one)
    private var scene: MTLTexture?, quarter: MTLTexture?, blurred: MTLTexture?, blur: MPSImageGaussianBlur?, scaler: MPSImageBilinearScale?
    private var lastTime = 0.0, dim: Float = 1

    init() {
        let device = MTLCreateSystemDefaultDevice()!, lib = device.makeDefaultLibrary()!
        queue = device.makeCommandQueue()!
        func pipe(_ v: String, _ f: String, blend: Bool) -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: v); d.fragmentFunction = lib.makeFunction(name: f)
            let a = d.colorAttachments[0]!
            a.pixelFormat = .rgba16Float
            if blend {   // premultiplied "over"; alpha 0 makes it additive (used by the glows)
                a.isBlendingEnabled = true
                a.sourceRGBBlendFactor = .one; a.sourceAlphaBlendFactor = .one
                a.destinationRGBBlendFactor = .oneMinusSourceAlpha; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try! device.makeRenderPipelineState(descriptor: d)
        }
        glyphPipe = pipe("glyphVertex", "glyphFragment", blend: true)
        compositePipe = pipe("fullscreenVertex", "compositeFragment", blend: false)
        super.init(frame: .zero, device: device)
        delegate = self
        colorPixelFormat = .rgba16Float
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
        enableSetNeedsDisplay = false
        changed(from: nil)
    }
    required init(coder: NSCoder) { fatalError() }

    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); preferredFramesPerSecond = window?.screen?.maximumFramesPerSecond ?? 60; refresh() }

    private func refresh() {
        isPaused = !(started && !held && shown)
        if isPaused && window != nil { draw() }               // still show setting changes while paused
    }

    private func changed(from o: RainSettings?) {
        let s = settings
        if o?.theme != s.theme {
            let p = s.theme.palette, f = { (h: UInt32) in SIMD3<Float>(Float(h >> 16 & 255), Float(h >> 8 & 255), Float(h & 255)) / 255 }
            let (h, b, d) = (f(p.head), f(p.bright), f(p.dark))
            palette = (h, mix(h, b, t: 0.5), b, d, mix(h, b, t: 0.4))
        }
        if o?.glyphs != s.glyphs { alphabet = Alphabet(s.glyphs) }
        if o == nil || o!.glyphs != s.glyphs || o!.size != s.size || o!.depth != s.depth { dirty = true }
        (layer as? CAMetalLayer)?.wantsExtendedDynamicRangeContent = s.hdr
        refresh()
    }

    // MARK: Simulation

    private enum Spawn { case fill, top, next }
    /// Each column has three drop slots; density decides which are live, so it can change without a reset.
    private func live(_ c: LayerConfig) -> [Double] { [min(1, settings.density), c.extra * settings.density, max(0, settings.density - 1) * c.extra] }

    private func spawn(_ L: Layer, _ d: inout Drop, _ mode: Spawn) {
        let r = Double(L.rows)
        switch mode {
        case .fill: d.y = rnd(-r * 0.3...r * 1.1)
        case .top: d.y = -rnd(0...r * 1.2)
        case .next: d.y = -rnd(1...max(1, r * 0.5 / settings.density))
        }
        d.last = Int(d.y.rounded(.down)); d.v = rnd(L.cfg.speed); d.len = Int(rnd(L.cfg.len))
    }

    private func build(_ mode: Spawn) {
        dirty = false
        let w = Int(drawableSize.width), h = Int(drawableSize.height)
        guard w > 0, h > 0, let device else { return }
        let scale = bounds.width > 0 ? min(2, Double(drawableSize.width / bounds.width)) : 2
        let cfgs = settings.depth ? deepLayers : flatLayers, old = layers, hanzi = settings.glyphs.contains(.hanzi)
        layers = cfgs.enumerated().map { i, cfg in
            let ch = max(6, Int((cfg.size * settings.size * scale).rounded())), cw = Int((Double(ch) * (hanzi ? 0.94 : 0.74)).rounded())
            let L = Layer(cfg, ch: ch, cw: cw, width: w, height: h, alphabet: alphabet)
            let was = mode == .fill && old.count == cfgs.count ? old[i] : nil
            L.drops = (0..<L.cols).map { c in
                guard let was else { return (0..<3).map { _ in var d = Drop(); spawn(L, &d, mode); return d } }
                let j = c * was.cols / L.cols, dup = c > 0 && (c - 1) * was.cols / L.cols == j, k = Double(L.rows) / Double(was.rows)   // keep the rain continuous across resizes
                return was.drops[j].map { d in
                    var n = d; n.y = d.y * k + (dup ? rnd(-Double(L.rows) * 0.25...Double(L.rows) * 0.25) : 0)
                    n.last = Int(n.y.rounded(.down)); if dup { n.u = Double.random(in: 0..<1) }
                    return n
                }
            }
            makeAtlas(L, device: device, blur: cfg.blur * scale)
            return L
        }
        let size = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        size.usage = [.renderTarget, .shaderRead]; size.storageMode = .private
        scene = device.makeTexture(descriptor: size)
        let q = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: max(1, w / 4), height: max(1, h / 4), mipmapped: false)
        q.usage = [.shaderRead, .shaderWrite]; q.storageMode = .private
        quarter = device.makeTexture(descriptor: q); blurred = device.makeTexture(descriptor: q)
        blur = MPSImageGaussianBlur(device: device, sigma: Float(10 * scale / 4)); scaler = MPSImageBilinearScale(device: device)
    }

    /// White glyphs on black, wrapped into rows of 64; far layers get their depth blur baked in.
    private func makeAtlas(_ L: Layer, device: MTLDevice, blur: Double) {
        let n = alphabet.chars.count, per = min(n, 64), rows = (n + per - 1) / per, w = per * L.cw, h = rows * L.ch
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
        ctx.setFillColor(gray: 1, alpha: 1)
        let size = (Double(L.ch) * 0.8).rounded()
        let fonts = [CTFontCreateWithName("HiraginoSans-W3" as CFString, size, nil), CTFontCreateWithName("PingFangSC-Regular" as CFString, size, nil)]
        L.uv = alphabet.chars.enumerated().map { i, g in
            let col = i % per, row = i / per, han = g.unicodeScalars.first.map { (0x4E00...0x9FFF).contains($0.value) } ?? false
            let font = fonts[han ? 1 : 0], key = NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(g), attributes: [.font: font, key: true]))
            var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
            let width = CTLineGetTypographicBounds(line, &asc, &desc, &lead)
            let cx = CGFloat(col * L.cw) + CGFloat(L.cw) / 2, cy = CGFloat(h - row * L.ch) - CGFloat(L.ch) / 2
            ctx.saveGState()
            if g.unicodeScalars.first.map({ (0xFF66...0xFF9D).contains($0.value) }) == true { ctx.translateBy(x: cx * 2, y: 0); ctx.scaleBy(x: -1, y: 1) }   // katakana mirrored, as in the film
            ctx.textPosition = CGPoint(x: cx - width / 2, y: cy - (asc - desc) / 2 - CGFloat(L.ch) * 0.04)
            CTLineDraw(line, ctx)
            ctx.restoreGState()
            return SIMD4(Float(col * L.cw) / Float(w), Float(row * L.ch) / Float(h), Float(L.cw) / Float(w), Float(L.ch) / Float(h))
        }
        if blur > 0, let img = ctx.makeImage(), let data = ctx.data {
            let out = CIImage(cgImage: img).clampedToExtent().applyingGaussianBlur(sigma: blur).cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
            ci.render(out, toBitmap: data, rowBytes: w, bounds: out.extent, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: w, height: h, mipmapped: false)
        guard let t = device.makeTexture(descriptor: d), let data = ctx.data else { return }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: w)
        L.atlas = t
    }

    private func step(_ L: Layer, _ dt: Double) {
        let th = live(L.cfg)
        for _ in 0..<Int(Double(L.cols * L.rows) * 0.1 * dt + Double.random(in: 0..<1)) { L.grid[Int.random(in: 0..<L.grid.count)] = alphabet.pick() }  // trails shimmer
        for c in 0..<L.cols { for i in 0..<3 {
            var d = L.drops[c][i]
            defer { L.drops[c][i] = d }
            if d.u >= th[i] { d.on = false; continue }
            if !d.on { d.on = true; spawn(L, &d, .next) }
            d.y += d.v * dt
            let h = Int(d.y.rounded(.down)), lo = max(0, d.last + 1), hi = min(h, L.rows - 1)
            if lo <= hi { for r in lo...hi { L.grid[r * L.cols + c] = alphabet.pick() } }                       // the head leaves fresh glyphs
            d.last = h
            if h >= 0 && h < L.rows && Double.random(in: 0..<1) < 6 * dt { L.grid[h * L.cols + c] = alphabet.pick() }  // and mutates ~6/s
            if h - d.len > L.rows { spawn(L, &d, .next) }
        } }
    }

    private func emit(_ L: Layer, into out: inout [Instance], boost: Float) {
        let th = live(L.cfg), p = palette, la = Float(L.cfg.alpha), cw = Float(L.cw), ch = Float(L.ch), glow = Float(settings.glow)
        for c in 0..<L.cols { for i in 0..<3 {
            let d = L.drops[c][i]
            guard d.on, d.u < th[i] else { continue }
            let h = Int(d.y.rounded(.down)), f = d.y - Double(h)
            var k = min(d.len - 1, h)
            while k >= 0 {
                let r = h - k
                if r < L.rows {
                    let t = min(1, (Double(k) + f) / Double(d.len)), a = Float(pow(1 - t, 1.5)) * la                     // fades smoothly, no per-row steps
                    let rgb = k == 0 ? p.head * boost : k == 1 ? p.near : mix(p.bright, p.dark, t: Float(pow(min(1, t * 7 / 6), 0.85)))
                    out.append(Instance(pos: [Float(c) * cw, Float(r) * ch], size: [cw, ch], uv: L.uv[Int(L.grid[r * L.cols + c])], color: SIMD4(rgb * a, a)))
                }
                k -= 1
            }
            if glow > 0 && h >= 0 && h < L.rows {
                out.append(Instance(pos: [Float(c) * cw + cw / 2 - ch, Float(h) * ch + ch / 2 - ch], size: [ch * 2, ch * 2],
                                    uv: SIMD4(p.bright, -1), color: SIMD4(p.lit * boost, 0.4 * la * glow)))
            }
        } }
    }

    // MARK: MTKViewDelegate

    func mtkView(_ v: MTKView, drawableSizeWillChange size: CGSize) {
        dirty = true
        DispatchQueue.main.async { [weak self] in if let self, self.isPaused { self.draw() } }   // a paused view still follows resizes
    }

    func draw(in v: MTKView) {
        let now = CACurrentMediaTime(), dt = isPaused || lastTime == 0 ? 0 : min(0.05, now - lastTime)
        lastTime = isPaused ? 0 : now
        if dirty { build(layers.isEmpty ? .top : .fill) }
        guard let scene, let quarter, let blurred, let cb = queue.makeCommandBuffer() else { return }
        dim += ((dimmed ? 0.3 : 1) - dim) * (dt > 0 ? min(1, Float(dt / 0.2)) : 1)

        // Lead glyphs reach for the screen's headroom (up to 4× white) when HDR is on.
        let headroom = settings.hdr ? Float(min(4, window?.screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1)) : 1
        let boost = 1.055 * pow(headroom, 1 / 2.4) - 0.055
        var inst: [Instance] = [], ranges: [Range<Int>] = []
        for L in layers {
            if started && dt > 0 { step(L, dt * settings.speed) }
            let s = inst.count
            if started { emit(L, into: &inst, boost: boost) }
            ranges.append(s..<inst.count)
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = scene; pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1); pass.colorAttachments[0].storeAction = .store
        if let enc = cb.makeRenderCommandEncoder(descriptor: pass) {
            if !inst.isEmpty, let buf = device?.makeBuffer(bytes: inst, length: inst.count * MemoryLayout<Instance>.stride) {
                var vp = SIMD2<Float>(Float(scene.width), Float(scene.height))
                enc.setRenderPipelineState(glyphPipe)
                enc.setVertexBuffer(buf, offset: 0, index: 0); enc.setVertexBytes(&vp, length: 8, index: 1)
                for (L, r) in zip(layers, ranges) where !r.isEmpty {
                    enc.setFragmentTexture(L.atlas, index: 0)
                    enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: r.count, baseInstance: r.lowerBound)
                }
            }
            enc.endEncoding()
        }
        let bloom = settings.glow > 0
        if bloom {
            scaler?.encode(commandBuffer: cb, sourceTexture: scene, destinationTexture: quarter)
            blur?.encode(commandBuffer: cb, sourceTexture: quarter, destinationTexture: blurred)
        }
        if let rpd = currentRenderPassDescriptor, let drawable = currentDrawable, let enc = cb.makeRenderCommandEncoder(descriptor: rpd) {
            var post = SIMD2<Float>(bloom ? Float(min(1, 0.85 * settings.glow)) : 0, dim)
            enc.setRenderPipelineState(compositePipe)
            enc.setFragmentTexture(scene, index: 0); enc.setFragmentTexture(bloom ? blurred : scene, index: 1)
            enc.setFragmentBytes(&post, length: 8, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
            cb.present(drawable)
        }
        cb.commit()
    }
}

/// HDR highlights need a display that can go brighter than white.
var hdrAvailable: Bool { NSScreen.screens.contains { $0.maximumPotentialExtendedDynamicRangeColorComponentValue > 1 } }
