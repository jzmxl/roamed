import AVFoundation
import Photos
import SwiftUI

/// Works out what every moment of a trip's replay looks like. The screen and the saved video both use this.
struct Replay {
    let trip: Trip, book: Book, look: Look, path: [Spot], legs: [Double], hops: [Hop], times: [(start: Double, land: Double)], length: Double
    var pictures: [Int: UIImage] = [:]
    init(trip: Trip, book: Book, look: Look) {
        self.trip = trip; self.book = book; self.look = look; path = trip.path(book.home); legs = zip(path, path.dropFirst()).map { distance($0.lat, $0.lon, $1.lat, $1.lon) }
        let n = max(1, legs.count), quick = n > 12 ? 12.0 / Double(n) : 1; var t = 1.4, l: [(start: Double, land: Double)] = []
        for (i, d) in legs.enumerated() { let fly = (1.3 + min(1.6, d / 3500)) * quick; l.append((start: t, land: t + fly)); t += fly + (i == legs.count - 1 ? 0.4 : 1.7 * quick) }
        times = l; length = t + 2.6; var h: [Hop] = []; for i in legs.indices { h += Hop.curve(path[i], path[i + 1], Double(i), Double(i + 1), look.arc) }; hops = h
    }
    struct Moment { var scene: GlobeScene, stop: Int?, shown: Double, km: Double, ended: Double }
    func moment(_ t: Double, _ r: GlobeRenderer) -> Moment {
        var i = 0, f = 0.0; for (k, x) in times.enumerated() where t >= x.start { i = k; f = min(1, (t - x.start) / (x.land - x.start)) }
        let e = Camera.ease(f), progress = Double(i) + e; var s = GlobeScene(); s.look = look; s.hops = hops; s.progress = t < 1.4 ? -1 : progress; s.time = t; s.radius = 0.84
        guard path.count > 1 else { return Moment(scene: s, stop: nil, shown: 0, km: 0, ended: 0) }
        let a = path[i], b = path[i + 1], p = route(a, b, steps: 40), at = p[min(40, Int(e * 40))], nx = p[min(40, Int(e * 40) + 1)], u = e * 40 - floor(e * 40), here = Spot(lat: at.lat + (nx.lat - at.lat) * u, lon: at.lon + (nx.lon - at.lon) * u)
        func close(_ km: Double) -> Double { max(1.1, min(11, 5200 / max(260, km))) }
        let z0 = close(i > 0 ? min(legs[i - 1], legs[i]) : legs[i]), z1 = close(i < legs.count - 1 ? min(legs[i], legs[i + 1]) : legs[i]), mid = close(legs[i] * 1.35)
        var z = exp(log(z0) + (log(z1) - log(z0)) * e) * (1 - sin(e * .pi)) + min(mid, min(z0, z1)) * sin(e * .pi)
        let done = times.last!.land, out = Camera.ease((t - done - 0.2) / 1.5), intro = Camera.ease(t / 1.4); z = 1 + (z - 1) * intro
        s.cam = Camera(lon: here.lon, lat: here.lat, zoom: z); if out > 0 { s.cam = s.cam.toward(wide(1), out, dip: false) }
        let rad = Float.pi / 180; s.drops = path.dropFirst().dropLast().enumerated().filter { Double($0.offset + 1) <= progress + 0.02 }.map { Drop(at: [Float($0.element.lon) * rad, Float($0.element.lat) * rad, 12, 0], color: look.pin) }
        if t >= 1.4 && out < 0.5 { s.drops += [Drop(at: [Float(here.lon) * rad, Float(here.lat) * rad, 44, 2], color: look.arc), Drop(at: [Float(here.lon) * rad, Float(here.lat) * rad, 11, 0], color: look.arc)] }
        let landed = t >= times[i].land && i < legs.count - 1, gone = i + 1 < times.count ? times[i + 1].start : length
        let shown = landed ? min(1, (t - times[i].land) / 0.25) * min(1, max(0, (gone - t) / 0.2)) : 0
        return Moment(scene: s, stop: landed ? i : nil, shown: shown, km: t < 1.4 ? 0 : legs.prefix(i).reduce(0, +) + legs[i] * e, ended: out)
    }
    private func wide(_ aspect: Double) -> Camera {
        var x0 = path[0].lon, x1 = x0, y0 = path[0].lat, y1 = y0, l = x0
        for p in path { l += Camera.wrap(p.lon - l); x0 = min(x0, l); x1 = max(x1, l); y0 = min(y0, p.lat); y1 = max(y1, p.lat) }
        var c = Camera.looking(at: [x0 - 1, y0 - 1, x1 + 1, y1 + 1], aspect: 1, flat: false, most: 8); c.zoom = max(1, c.zoom * 0.86); return c
    }
    func poster(_ r: GlobeRenderer, aspect: Double) -> GlobeScene {
        var s = GlobeScene(); s.look = look; s.states = r.states(book, chosen: nil); s.hops = hops; s.radius = 0.9; let k = Float.pi / 180; if path.count > 1 { s.cam = wide(aspect) }
        s.drops = path.dropFirst().dropLast().map { Drop(at: [Float($0.lon) * k, Float($0.lat) * k, 12, 0], color: look.pin) }; return s
    }
    /// Writes the words and photos over the map. `size` is in points for a picture 390 wide.
    func words(_ m: Moment, size: CGSize) {
        let w = size.width, text = UIColor(look.text), soft = UIColor(look.soft), acc = UIColor(look.look2)
        func put(_ s: String, _ f: UIFont, _ c: UIColor, y: CGFloat, alpha: Double = 1) { let p = NSMutableParagraphStyle(); p.alignment = .center; p.lineBreakMode = .byTruncatingTail; NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c.withAlphaComponent(alpha), .paragraphStyle: p]).draw(with: CGRect(x: 24, y: y, width: w - 48, height: f.lineHeight * 1.2), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil) }
        // Fade the map out behind the words, so they can be read over any country.
        if let c = UIGraphicsGetCurrentContext(), let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [0.96, 0.85, 0].map { UIColor(look.bg).withAlphaComponent($0).cgColor } as CFArray, locations: [0, 0.55, 1]) {
            c.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height * 0.235), options: []); c.drawLinearGradient(g, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: 0, y: size.height * 0.735), options: [])
        }
        put(trip.name, look.uiFont(34), text, y: size.height * 0.085); put(trip.start.formatted(.dateTime.month(.wide).year()), look.uiFont(18, bold: false), soft, y: size.height * 0.085 + 42)
        put("\(miles(m.km).formatted()) miles", look.uiFont(26), acc, y: size.height * 0.815)
        if m.ended > 0.3 { put("\(trip.days) \(trip.days == 1 ? "day" : "days"), \(trip.stops.count) \(trip.stops.count == 1 ? "stop" : "stops")", look.uiFont(19, bold: false), soft, y: size.height * 0.815 + 34, alpha: (m.ended - 0.3) / 0.7) }
        guard let i = m.stop, i < trip.stops.count, m.shown > 0, let c = UIGraphicsGetCurrentContext() else { return }
        let s = trip.stops[i], y = size.height * 0.635, name = NSAttributedString(string: s.name, attributes: [.font: look.uiFont(27), .foregroundColor: UIColor(look.text)]), tw = min(w - 60, name.size().width), date = s.date.map { NSAttributedString(string: $0.formatted(.dateTime.day().month(.wide)), attributes: [.font: look.uiFont(16, bold: false), .foregroundColor: UIColor(look.soft)]) }
        c.saveGState(); c.setAlpha(m.shown); c.translateBy(x: 0, y: (1 - m.shown) * 14); let photo = pictures[i]
        if let q = photo { // the first good photo from this stop, as a print
            let side: CGFloat = 150, r = CGRect(x: w / 2 - side / 2, y: y - side - 34, width: side, height: side); c.saveGState(); c.translateBy(x: r.midX, y: r.midY); c.rotate(by: i % 2 == 0 ? -0.05 : 0.05); c.translateBy(x: -r.midX, y: -r.midY)
            UIColor.white.setFill(); c.setShadow(offset: CGSize(width: 0, height: 4), blur: 12, color: UIColor.black.withAlphaComponent(0.4).cgColor); c.fill(r.insetBy(dx: -8, dy: -8)); c.setShadow(offset: .zero, blur: 0, color: nil); c.clip(to: r); let k = max(side / q.size.width, side / q.size.height); q.draw(in: CGRect(x: r.midX - q.size.width * k / 2, y: r.midY - q.size.height * k / 2, width: q.size.width * k, height: q.size.height * k)); c.restoreGState()
        }
        let box = CGRect(x: w / 2 - max(tw, date?.size().width ?? 0) / 2 - 22, y: y, width: max(tw, date?.size().width ?? 0) + 44, height: date == nil ? 52 : 74); UIColor(look.card).withAlphaComponent(0.94).setFill(); UIBezierPath(roundedRect: box, cornerRadius: 14).fill()
        name.draw(with: CGRect(x: w / 2 - tw / 2, y: y + 10, width: tw + 1, height: 34), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil); if let d = date { d.draw(at: CGPoint(x: w / 2 - d.size().width / 2, y: y + 45)) }
        c.restoreGState()
    }
    func frame(_ t: Double, _ r: GlobeRenderer, states: MTLBuffer) -> UIImage? {
        var m = moment(t, r); m.scene.states = states; guard let map = r.image(m.scene, size: CGSize(width: 1080, height: 1920), px: 2.77) else { return nil }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1080.0 / 390; f.opaque = true; let size = CGSize(width: 390, height: 1920 / f.scale)
        return UIGraphicsImageRenderer(size: size, format: f).image { _ in UIImage(cgImage: map).draw(in: CGRect(origin: .zero, size: size)); words(m, size: size) }
    }
    /// Makes an upright 1080p video at 30 frames a second.
    func film(progress: @escaping (Double) -> Void) async throws -> URL {
        guard let r = GlobeRenderer.shared else { throw CocoaError(.featureUnsupported) }
        let u = URL.temporaryDirectory.appendingPathComponent((trip.name.components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted).joined()) + ".mp4"); try? FileManager.default.removeItem(at: u)
        let w = try AVAssetWriter(outputURL: u, fileType: .mp4), i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1080, AVVideoHeightKey: 1920, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 12_000_000]])
        i.expectsMediaDataInRealTime = false; let a = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 1080, kCVPixelBufferHeightKey as String: 1920])
        w.add(i); guard w.startWriting() else { throw w.error ?? CocoaError(.fileWriteUnknown) }; w.startSession(atSourceTime: .zero)
        let st = r.states(book, chosen: nil), n = Int(length * 30)
        for k in 0..<n {
            try Task.checkCancellation(); while !i.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(8)); if w.status == .failed { throw w.error ?? CocoaError(.fileWriteUnknown) } }
            try autoreleasepool {
                guard let img = frame(Double(k) / 30, r, states: st)?.cgImage, let pool = a.pixelBufferPool else { throw CocoaError(.fileWriteUnknown) }
                var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, pool, &b); guard let b else { throw CocoaError(.fileWriteUnknown) }; CVPixelBufferLockBaseAddress(b, []); defer { CVPixelBufferUnlockBaseAddress(b, []) }
                CGContext(data: CVPixelBufferGetBaseAddress(b), width: 1080, height: 1920, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.draw(img, in: CGRect(x: 0, y: 0, width: 1080, height: 1920))
                if !a.append(b, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: 30)) { throw w.error ?? CocoaError(.fileWriteUnknown) }
            }
            if k % 6 == 0 { progress(Double(k) / Double(n)) }
        }
        i.markAsFinished(); await w.finishWriting(); if w.status != .completed { throw w.error ?? CocoaError(.fileWriteUnknown) }; return u
    }
}
private extension Look { var look2: Color { self == .gold ? accent : second } }

/// Plays the replay on screen.
final class Player: UIView {
    let replay: Replay, map = GlobeControl(), over = UIView(); private var link: CADisplayLink?, begun = CACurrentMediaTime(); var onEnd: (() -> Void)?; private let states: MTLBuffer?
    private final class Words: UIView { var body: ((CGSize) -> Void)?; override func draw(_ r: CGRect) { guard let c = UIGraphicsGetCurrentContext() else { return }; let k = bounds.width / 390; c.scaleBy(x: k, y: k); body?(CGSize(width: 390, height: bounds.height / k)) } }
    private let words = Words()
    init(_ r: Replay) {
        replay = r; states = GlobeRenderer.shared?.states(r.book, chosen: nil); super.init(frame: .zero); words.backgroundColor = .clear; words.isOpaque = false; map.view.isUserInteractionEnabled = false; map.view.accessibilityElementsHidden = true; addSubview(map.view); addSubview(words)
    }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() { map.view.frame = bounds; words.frame = bounds }
    override func didMoveToWindow() { link?.invalidate(); link = nil; if window != nil { play() } else { map.sleep() } }
    func play() { begun = CACurrentMediaTime(); link?.invalidate(); link = CADisplayLink(target: self, selector: #selector(tick)); link?.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60); link?.add(to: .main, forMode: .common) }
    @objc private func tick() {
        guard let r = GlobeRenderer.shared else { return }; var t = CACurrentMediaTime() - begun; if let f = Trial.value("at").flatMap(Double.init) { t = f }
        var m = replay.moment(min(t, replay.length), r); m.scene.states = states; map.show(m.scene); words.body = { [replay] s in replay.words(m, size: s) }; words.setNeedsDisplay()
        if t >= replay.length { link?.invalidate(); link = nil; onEnd?() }
    }
}
struct PlayerView: UIViewRepresentable { let player: Player; func makeUIView(context: Context) -> Player { player }; func updateUIView(_ v: Player, context: Context) {} }

struct ReplayScreen: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; @Environment(\.dismiss) private var dismiss
    let trip: Trip, photos: [PHAsset]
    @State private var player: Player?; @State private var ended = false; @State private var making: Double?; @State private var job: Task<Void, Never>?; @State private var gift: Gift?; @State private var problem: String?
    var body: some View {
        ZStack {
            look.bg.ignoresSafeArea(); if let p = player { PlayerView(player: p).ignoresSafeArea().accessibilityLabel("Replay of \(trip.name)") }
            VStack {
                HStack { Spacer(); Button { job?.cancel(); dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(RoundButton()).accessibilityLabel("Close") }; Spacer()
                if let m = making { VStack(spacing: 10) { ProgressView(value: m).tint(look.accent); HStack { Text("Making your video, \(Int(m * 100))%"); Spacer(); Button("Stop") { job?.cancel(); making = nil }.foregroundStyle(look.accent).frame(minHeight: 44) } }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4).background(look.card, in: RoundedRectangle(cornerRadius: 14)) }
                else if ended { HStack(spacing: 10) { Button { ended = false; player?.play() } label: { Label("Again", systemImage: "arrow.counterclockwise") }.buttonStyle(MainButton(quiet: true)); Button { film() } label: { Label("Save video", systemImage: "square.and.arrow.up") }.buttonStyle(MainButton()) } }
                else { Button { film() } label: { Label("Save video", systemImage: "square.and.arrow.up") }.font(look.font(16, bold: true)).padding(.horizontal, 16).frame(minHeight: 44).background(look.card, in: Capsule()).buttonStyle(.plain) }
            }.padding(18).font(look.font(17)).foregroundStyle(look.text)
        }
        .task { await prepare() }.sheet(item: $gift) { Shared(items: [$0.url]) }.onDisappear { job?.cancel() }
        .alert("The video wasn't made", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) { Button("OK") {} } message: { Text(problem ?? "") }
    }
    private func prepare() async {
        guard player == nil else { return }; var r = Replay(trip: trip, book: app.book, look: look)
        for (i, s) in trip.stops.enumerated() { let near = photos.filter { a in a.location.map { distance($0.coordinate.latitude, $0.coordinate.longitude, s.lat, s.lon) < 60 } ?? false }; if let a = near.first(where: \.isFavorite) ?? near.dropFirst(near.count / 2).first, let p = await TripPhotos.picture(a, 600) { r.pictures[i] = p } }
        let p = Player(r); p.onEnd = { withAnimation { ended = true } }; player = p; if Trial.value("screen") == "video" { film() }
    }
    private func film() {
        guard making == nil, let r = player?.replay else { return }; making = 0; UIApplication.shared.isIdleTimerDisabled = true
        job = Task.detached(priority: .userInitiated) {
            do { let u = try await r.film { p in Task { @MainActor in if making != nil { making = p } } }; await MainActor.run { making = nil; if Trial.value("screen") == "video" { try? FileManager.default.copyItem(at: u, to: URL.documentsDirectory.appendingPathComponent("replay.mp4")) } else { gift = Gift(url: u) } } }
            catch is CancellationError {} catch { let e = error.localizedDescription; await MainActor.run { making = nil; problem = e } }
            await MainActor.run { UIApplication.shared.isIdleTimerDisabled = false }
        }
    }
}
