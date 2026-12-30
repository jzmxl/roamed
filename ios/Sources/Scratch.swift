import MapKit
import SwiftUI

/// A square window on the map around one place, drawn the same way as Apple's satellite pictures so the two line up.
struct Window {
    let x: Double, y: Double, side: Double, middle: Double, size: CGFloat
    init(_ b: [Double], size: CGFloat) {
        let a = Self.merc(b[0], min(83, b[3])), z = Self.merc(b[2], max(-83, b[1])), s = max(z.x - a.x, z.y - a.y, 0.00004) * 1.16
        side = s; x = (a.x + z.x) / 2 - s / 2; y = (a.y + z.y) / 2 - s / 2; middle = (b[0] + b[2]) / 2; self.size = size
    }
    static func merc(_ lon: Double, _ lat: Double) -> (x: Double, y: Double) { ((lon + 180) / 360, 0.5 - log(tan(.pi / 4 + lat * .pi / 360)) / (2 * .pi)) }
    func point(_ lon: Double, _ lat: Double) -> CGPoint { var l = lon; if l - middle > 180 { l -= 360 } else if l - middle < -180 { l += 360 }; let m = Self.merc(l, max(-84, min(84, lat))); return CGPoint(x: (m.x - x) / side * size, y: (m.y - y) / side * size) }
    func place(_ px: Double, _ py: Double) -> (lon: Double, lat: Double) { ((x + px * side) * 360 - 180, (2 * atan(exp((0.5 - (y + py * side)) * 2 * .pi)) - .pi / 2) * 180 / .pi) }
    func path(_ w: World, _ t: Target) -> CGPath {
        let p = CGMutablePath(); for k in t.region.map({ w.ringsOfRegion[$0] }) ?? w.ringsOfCountry[t.country] { let l = w.points(k).map { point($0.lon, $0.lat) }; if l.count > 2 { p.addLines(between: l); p.closeSubpath() } }; return p
    }
    var rect: MKMapRect? { let k = MKMapSize.world.width; return x < 0 || x + side > 1 || y < 0 || y + side > 1 ? nil : MKMapRect(x: x * k, y: y * k, width: side * k, height: side * k) }
}

enum Art {
    private static func pixels(_ name: String) -> (Data, Int, Int, Int)? {
        guard let u = Bundle.main.url(forResource: name, withExtension: "jpg"), let i = UIImage(contentsOfFile: u.path)?.cgImage else { return nil }
        let w = i.width, h = i.height; var d = Data(count: w * h * 4)
        d.withUnsafeMutableBytes { p in CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)) }
        return (d, w, h, w * 4)
    }
    /// The picture under the foil, from the maps inside the app.
    static func under(_ f: Window, look: Look, ink: Int) -> UIImage? {
        let n = 540; var out = [UInt8](repeating: 255, count: n * n * 4)
        if look == .passport {
            let c = UIColor(Look.inks[ink % 6]); var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0; c.getRed(&r, green: &g, blue: &b, alpha: nil)
            for y in 0..<n { for x in 0..<n { let k = (y * n + x) * 4, t: CGFloat = (x + y) % 14 < 5 ? 0.20 : 0.07; out[k] = UInt8((r + (1 - r) * t) * 255); out[k + 1] = UInt8((g + (1 - g) * t) * 255); out[k + 2] = UInt8((b + (1 - b) * t) * 255) } }
        } else {
            guard let (d, w, h, row) = pixels(look == .gold ? "day" : "lights") else { return nil }
            let low: [Double] = [0.86, 0.55, 0.22], high: [Double] = [1.0, 0.97, 0.85], gold = look == .gold, dw = Double(w), dh = Double(h)
            d.withUnsafeBytes { p in
                for y in 0..<n {
                    let lat = f.place(0, (Double(y) + 0.5) / Double(n)).lat, v = min(dh - 1.001, max(0, (0.5 - lat / 180) * dh - 0.5)), top = Int(v) * row, below = (Int(v) + 1) * row, fy = v - Double(Int(v))
                    for x in 0..<n {
                        let lon = f.place((Double(x) + 0.5) / Double(n), 0).lon; var u = ((lon / 360 + 0.5) * dw - 0.5).truncatingRemainder(dividingBy: dw); if u < 0 { u += dw }
                        let x0 = (Int(u) % w) * 4, x1 = ((Int(u) + 1) % w) * 4, fx = u - floor(u), k = (y * n + x) * 4
                        for q in 0..<3 {
                            let a = Double(p[top + x0 + q]), b = Double(p[top + x1 + q]), c = Double(p[below + x0 + q]), e = Double(p[below + x1 + q])
                            let t = a + (b - a) * fx, m = c + (e - c) * fx, s = (t + (m - t) * fy) / 255
                            var r = 0.0; if gold { r = pow(s, 0.8) * 1.28 + 0.02 } else { let g = min(1, max(0, (s - 0.1) * 1.8)); r = low[q] + (high[q] - low[q]) * g }
                            out[k + q] = UInt8(max(0, min(255, r * 255)))
                        }
                    }
                }
            }
        }
        guard let p = CGDataProvider(data: Data(out) as CFData), let i = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        return UIImage(cgImage: i)
    }
    /// A sharper satellite picture from Apple Maps, when there's a connection.
    @MainActor static func satellite(_ f: Window) async -> UIImage? {
        guard let r = f.rect else { return nil }; let o = MKMapSnapshotter.Options(); o.mapRect = r; o.size = CGSize(width: f.size, height: f.size); o.preferredConfiguration = MKImageryMapConfiguration(elevationStyle: .flat)
        return try? await MKMapSnapshotter(options: o).start().image
    }
    static func foil(_ c: CGContext, _ s: CGFloat, _ look: Look) {
        let r = CGRect(x: 0, y: 0, width: s, height: s), stops: [[Int]] = [[0xB98B2C, 0xF1D487, 0xC99B3A, 0xE9C768, 0xA87A22], [0xE7DCC3, 0xFBF5E6, 0xE3D6BB, 0xF6EEDB, 0xDCCEB0], [0x2A3152, 0x3A4370, 0x262C4A, 0x39426D, 0x20263F]]
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops[look.index].map { UIColor(Look.hex($0)).cgColor } as CFArray, locations: [0, 0.28, 0.5, 0.74, 1])!
        c.drawLinearGradient(g, start: .zero, end: CGPoint(x: r.maxX, y: r.maxY), options: [])
        var n = 7; func rnd() -> CGFloat { n = (n &* 1103515245 &+ 12345) & 0x7fffffff; return CGFloat(n) / CGFloat(0x7fffffff) }
        c.setLineWidth(0.6)
        if look == .gold { for _ in 0..<240 { let y = rnd() * s, x = rnd() * s; c.setStrokeColor(UIColor(white: rnd() > 0.5 ? 1 : 0, alpha: 0.05 + rnd() * 0.07).cgColor); c.move(to: CGPoint(x: x, y: y)); c.addLine(to: CGPoint(x: x + 40 + rnd() * 120, y: y - 6)); c.strokePath() } }
        else if look == .passport { c.setStrokeColor(UIColor(Look.hex(0x8C7F69)).withAlphaComponent(0.35).cgColor); for k in stride(from: CGFloat(-20), to: s + 20, by: 9) { for ph in [0, CGFloat.pi] { c.move(to: CGPoint(x: 0, y: k)); for x in stride(from: CGFloat(0), through: s, by: 4) { c.addLine(to: CGPoint(x: x, y: k + sin(x / 17 + ph) * 6)) }; c.strokePath() } } }
        else { for _ in 0..<150 { let z = 0.6 + rnd() * 1.3; c.setFillColor(UIColor(white: 1, alpha: 0.25 + rnd() * 0.5).cgColor); c.fillEllipse(in: CGRect(x: rnd() * s, y: rnd() * s, width: z, height: z)) } }
    }
}

/// The foil. Rub it with a finger and it comes away.
final class Foil: UIView {
    private let ctx: CGContext, side: CGFloat, brush: CGFloat = 46, n = 46, flecks = CAEmitterLayer(), buzz = UIImpactFeedbackGenerator(style: .soft)
    private var todo = Set<Int>(), total = 0, last: CGPoint?, run: CGFloat = 0, done = false
    var onStart: (() -> Void)?, onDone: (() -> Void)?
    init?(side: CGFloat, shape: CGPath?, look: Look) {
        let k: CGFloat = 2, w = Int(side * k); guard let c = CGContext(data: nil, width: w, height: w, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx = c; self.side = side; super.init(frame: CGRect(x: 0, y: 0, width: side, height: side))
        c.translateBy(x: 0, y: CGFloat(w)); c.scaleBy(x: k, y: -k); c.saveGState(); let area = shape ?? CGPath(roundedRect: CGRect(x: 0, y: 0, width: side, height: side), cornerWidth: 18, cornerHeight: 18, transform: nil)
        c.addPath(area); c.clip(using: .evenOdd); Art.foil(c, side, look); c.restoreGState()
        let q = side / CGFloat(n); for y in 0..<n { for x in 0..<n where area.contains(CGPoint(x: (CGFloat(x) + 0.5) * q, y: (CGFloat(y) + 0.5) * q), using: .evenOdd) { todo.insert(y * n + x) } }; total = todo.count
        c.setBlendMode(.clear); c.setLineCap(.round); c.setLineWidth(brush); backgroundColor = .clear; isMultipleTouchEnabled = false; layer.contents = c.makeImage()
        let e = CAEmitterCell(); e.contents = UIGraphicsImageRenderer(size: CGSize(width: 6, height: 4)).image { x in UIColor(look == .gold ? Look.hex(0xE9C768) : look == .passport ? Look.hex(0xD9CBAE) : Look.hex(0x5A659C)).setFill(); x.fill(CGRect(x: 0, y: 0, width: 6, height: 4)) }.cgImage
        e.birthRate = 70; e.lifetime = 0.8; e.velocity = 90; e.velocityRange = 60; e.emissionLongitude = .pi / 2; e.emissionRange = .pi / 1.5; e.yAcceleration = 420; e.spin = 4; e.spinRange = 8; e.scale = 0.8; e.scaleRange = 0.5; e.alphaSpeed = -1
        flecks.emitterCells = [e]; flecks.birthRate = 0; flecks.emitterSize = CGSize(width: 30, height: 30); flecks.emitterShape = .rectangle; layer.addSublayer(flecks)
    }
    required init?(coder: NSCoder) { nil }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { guard !done, let p = t.first?.location(in: self) else { return }; onStart?(); buzz.prepare(); last = p; rub(p, p); flecks.birthRate = UIAccessibility.isReduceMotionEnabled ? 0 : 1 }
    override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) { guard !done, let x = t.first, let a = last else { return }; var from = a; for p in (e?.coalescedTouches(for: x) ?? [x]).map({ $0.location(in: self) }) { rub(from, p, show: false); from = p }; last = from; layer.contents = ctx.makeImage(); check() }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { last = nil; flecks.birthRate = 0 }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { touchesEnded(t, with: e) }
    private func rub(_ a: CGPoint, _ b: CGPoint, show: Bool = true) {
        ctx.move(to: a); ctx.addLine(to: b == a ? CGPoint(x: b.x + 0.1, y: b.y) : b); ctx.strokePath(); let d = hypot(b.x - a.x, b.y - a.y); run += d; if run > 13 { run = 0; buzz.impactOccurred(intensity: 0.55) }
        CATransaction.begin(); CATransaction.setDisableActions(true); flecks.emitterPosition = b; CATransaction.commit()
        let q = side / CGFloat(n), r = Int(brush / 2 / q); for k in 0...max(1, Int(d / q)) { let t = CGFloat(k) / CGFloat(max(1, Int(d / q))), x = Int((a.x + (b.x - a.x) * t) / q), y = Int((a.y + (b.y - a.y) * t) / q); for j in -r...r { for i in -r...r where i * i + j * j <= r * r && x + i >= 0 && x + i < n && y + j >= 0 { todo.remove((y + j) * n + x + i) } } }
        if show { layer.contents = ctx.makeImage() }
    }
    private func check() { if Double(todo.count) < Double(total) * 0.38 { finish() } }
    func finish() { guard !done else { return }; done = true; flecks.birthRate = 0; UINotificationFeedbackGenerator().notificationOccurred(.success); UIView.animate(withDuration: 0.45, animations: { self.alpha = 0 }) { _ in self.onDone?() } }
    /// Used by the automatic checks to show the foil half gone.
    func sample(all: Bool = false) {
        if all { let q = side / 9; for k in 0..<9 { rub(CGPoint(x: 0, y: (CGFloat(k) + 0.5) * q), CGPoint(x: side, y: (CGFloat(k) + 0.5) * q)); check() }; return }
        var a = CGPoint(x: side * 0.2, y: side * 0.25); for k in 1...5 { let b = CGPoint(x: k % 2 == 1 ? side * 0.62 : side * 0.3, y: side * (0.25 + 0.07 * CGFloat(k))); rub(a, b); a = b } }
}
struct FoilView: UIViewRepresentable { let foil: Foil; func makeUIView(context: Context) -> Foil { foil }; func updateUIView(_ v: Foil, context: Context) {} }

struct ScratchScreen: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; @Environment(\.dismiss) private var dismiss; @Environment(\.accessibilityReduceMotion) private var calm
    let target: Target
    @State private var under: UIImage?; @State private var foil: Foil?; @State private var shape: CGPath?; @State private var whole = false; @State private var open = false; @State private var started = false; @State private var year: Int?
    private let side = min(430, UIScreen.main.bounds.width) - 40
    var body: some View {
        let c = app.world.countries[target.country]
        VStack(spacing: 18) {
            HStack { Spacer(); Button { dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(RoundButton()).accessibilityLabel("Close") }
            VStack(spacing: 6) {
                Text(app.name(target)).font(look.font(34, bold: true, .largeTitle)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
                Text(target.region == nil ? c.k : c.n).foregroundStyle(look.soft)
            }
            Spacer(minLength: 0)
            ZStack {
                if let u = under { let i = Image(uiImage: u).resizable().frame(width: side, height: side); if let s = shape, !whole { i.clipShape(Path(s), style: FillStyle(eoFill: true)) } else { i.clipShape(RoundedRectangle(cornerRadius: 18)) } }
                if let s = shape { Path(s).stroke(look == .passport ? look.text.opacity(0.7) : .white.opacity(whole ? 0.95 : 0.6), lineWidth: whole ? 1.6 : 1) }
                if let f = foil, !open { FoilView(foil: f).accessibilityLabel("Foil over \(app.name(target))").accessibilityAction(named: "Scratch it all off") { f.finish() } }
            }.frame(width: side, height: side)
            Spacer(minLength: 0)
            if open && target.region == nil { Stamp(c, year, big: true).fixedSize().transition(calm ? .opacity : .scale(scale: 2.4).combined(with: .opacity)) }
            if open {
                YearPicker(year: $year).padding(.horizontal, 16).background(look.card, in: RoundedRectangle(cornerRadius: 12))
                Button("Done") { app.setYear(target, year); dismiss() }.buttonStyle(MainButton())
            } else {
                Text(started ? "Keep going" : "Rub the foil with your finger").foregroundStyle(look.soft)
                Button("Reveal it for me") { foil?.finish() }.font(look.font(17, bold: true)).foregroundStyle(look.accent).frame(minHeight: 50)
            }
        }
        .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity).background(look.bg).foregroundStyle(look.text).font(look.font(18))
        .task { await prepare() }
    }
    private func prepare() async {
        guard foil == nil else { return }; let w = app.world, c = w.countries[target.country], f = Window(target.region.map { w.regions[$0].b } ?? c.b, size: side), t = target, l = look
        let p = await Task.detached { f.path(w, t) }.value; shape = p; year = app.mark(target)?.year ?? Calendar.current.component(.year, from: Date())
        // Scattered islands are too small to rub, so cover the whole square instead.
        var hit = 0; let q = side / 40; for y in 0..<40 { for x in 0..<40 where p.contains(CGPoint(x: (CGFloat(x) + 0.5) * q, y: (CGFloat(y) + 0.5) * q), using: .evenOdd) { hit += 1 } }; whole = hit < 110
        guard let new = Foil(side: side, shape: whole ? nil : p, look: l) else { return }
        new.onStart = { started = true }; new.onDone = { withAnimation(.spring(duration: 0.45, bounce: 0.3)) { open = true }; app.reveal(target, year: year) }; foil = new
        under = await Task.detached { Art.under(f, look: l, ink: c.ink) }.value
        if Trial.value("screen") == "scratch" { new.sample() }; if Trial.value("screen") == "scratched" { new.sample(all: true) }
        if l == .gold, let s = await Art.satellite(f) { under = s }
    }
}
