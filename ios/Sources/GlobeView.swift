import CoreMotion
import MetalKit
import SwiftUI

/// Moves the map: spinning, pinching, flying to a place, unrolling to a flat map and scratching a country open.
@MainActor final class GlobeControl: NSObject, MTKViewDelegate, UIGestureRecognizerDelegate {
    let view = MTKView(frame: .zero, device: GlobeRenderer.shared?.device)
    private(set) var scene = GlobeScene()
    var onTap: (@MainActor (Spot, CGPoint) -> Void)?, onHold: (@MainActor (Spot, CGPoint) -> Void)?
    private var flight: (from: Camera, to: Camera, start: CFTimeInterval, time: Double)?, spin = CGVector.zero, last = CACurrentMediaTime(), wantFlat = false
    private var replaying = false, reveal: (country: Int, at: Spot, start: CFTimeInterval, size: Double)?, still = 0
    private let motion = CMMotionManager()

    override init() {
        super.init()
        view.colorPixelFormat = GlobeRenderer.format; view.depthStencilPixelFormat = .depth32Float; view.sampleCount = GlobeRenderer.samples; view.clearDepth = 1; view.preferredFramesPerSecond = 120
        view.delegate = self; view.isOpaque = true; view.isPaused = false; view.isAccessibilityElement = true; view.accessibilityTraits = .allowsDirectInteraction
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:))), pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))), tap = UITapGestureRecognizer(target: self, action: #selector(tap(_:)))
        let twice = UITapGestureRecognizer(target: self, action: #selector(twice(_:))), hold = UILongPressGestureRecognizer(target: self, action: #selector(hold(_:)))
        twice.numberOfTapsRequired = 2; tap.require(toFail: twice); pan.delegate = self; pinch.delegate = self; [pan, pinch, tap, twice, hold].forEach(view.addGestureRecognizer)
    }
    func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { a.view === b.view }
    func wake() { still = 0; if view.isPaused { last = CACurrentMediaTime(); view.isPaused = false } }

    func set(look: Look, regions: Bool, flat: Bool, states: MTLBuffer?, hops: [Hop], drops: [Drop]) {
        scene.look = look; scene.regions = regions; wantFlat = flat; scene.states = states; scene.hops = hops; scene.drops = drops; wake(); shimmer(look == .gold)
    }
    /// Shows exactly this picture, for replays.
    func show(_ s: GlobeScene) { replaying = true; scene = s; wantFlat = s.flat > 0.5; wake() }
    /// Tilting the phone moves the light across the foil.
    private func shimmer(_ on: Bool) {
        guard motion.isDeviceMotionAvailable, on != motion.isDeviceMotionActive else { return }
        if !on || UIAccessibility.isReduceMotionEnabled { motion.stopDeviceMotionUpdates(); scene.tilt = .zero; return }
        motion.deviceMotionUpdateInterval = 1 / 20
        motion.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }; let t = SIMD2<Double>(g.x * 0.9, (g.y + 0.75) * 0.7), d = t - self.scene.tilt
            if abs(d.x) + abs(d.y) > 0.03 { self.scene.tilt += d * 0.4; self.wake() }
        }
    }
    func sleep() { motion.stopDeviceMotionUpdates(); view.isPaused = true }

    func fly(to c: Camera, time: Double = 1.1) {
        spin = .zero; if UIAccessibility.isReduceMotionEnabled || time == 0 { scene.cam = c; flight = nil } else { flight = (scene.cam, c, CACurrentMediaTime(), time) }; wake()
    }
    func look(at b: [Double], most: Double = 40, time: Double = 1.1) { fly(to: .looking(at: b, aspect: aspect, flat: wantFlat, most: most), time: time) }
    private var aspect: Double { view.bounds.height > 0 ? view.bounds.width / view.bounds.height : 1 }
    func zoomOut() { var c = scene.cam; c.zoom = 1; if !wantFlat { c.lat = max(-35, min(45, c.lat)) } else { c.lat = 25 }; fly(to: c) }
    func open(_ country: Int, at s: Spot, size: Double) { if !UIAccessibility.isReduceMotionEnabled { reveal = (country, s, CACurrentMediaTime(), size); scene.anim = (country, s.lon, s.lat, 0) }; wake() }

    private var perUnit: Double { GlobeRenderer.scale(scene, view.bounds.size) }
    private var isFlat: Bool { scene.flat > 0.5 }
    func spot(_ p: CGPoint) -> Spot? {
        let b = view.bounds, k = perUnit; guard k > 0 else { return nil }
        return scene.cam.unproject(x: (p.x - b.midX - scene.shift.x * b.width) / k, y: -(p.y - b.midY - scene.shift.y * b.height) / k, flat: isFlat).map { Spot(lat: $0.lat, lon: $0.lon) }
    }
    func point(_ s: Spot) -> CGPoint? {
        let q = scene.cam.project(lon: s.lon, lat: s.lat, flat: isFlat), b = view.bounds; guard q.front else { return nil }
        return CGPoint(x: b.midX + scene.shift.x * b.width + q.x * perUnit, y: b.midY + scene.shift.y * b.height - q.y * perUnit)
    }
    /// How many degrees a fingertip covers.
    var reach: Double { min(4, 9 / max(1, perUnit) * 180 / .pi) }

    private func move(_ dx: Double, _ dy: Double) {
        let k = perUnit, deg = 180 / Double.pi; guard k > 0 else { return }
        if isFlat { scene.cam.lat = max(-80, min(82, Camera.unmill(Camera.mill(scene.cam.lat) + dy / k))); scene.cam.lon = Camera.wrap(scene.cam.lon - dx / k * deg) }
        else { scene.cam.lat = max(-85, min(85, scene.cam.lat + dy / k * deg)); scene.cam.lon = Camera.wrap(scene.cam.lon - dx / k * deg / max(0.25, cos(scene.cam.lat / deg))) }
    }
    @objc private func pan(_ g: UIPanGestureRecognizer) {
        flight = nil; spin = .zero; let t = g.translation(in: view); g.setTranslation(.zero, in: view); move(t.x, t.y)
        if g.state == .ended { let v = g.velocity(in: view); if hypot(v.x, v.y) > 60 { spin = CGVector(dx: v.x, dy: v.y) } }; wake()
    }
    @objc private func pinch(_ g: UIPinchGestureRecognizer) {
        flight = nil; spin = .zero; let p = g.location(in: view), was = spot(p); zoom(scene.cam.zoom * g.scale); g.scale = 1
        if let was, let now = spot(p) { scene.cam.lon = Camera.wrap(scene.cam.lon + Camera.wrap(was.lon - now.lon)); scene.cam.lat = max(-85, min(85, scene.cam.lat + was.lat - now.lat)) }; wake()
    }
    private func zoom(_ z: Double) { scene.cam.zoom = max(wantFlat ? 0.36 : Camera.zooms.lowerBound, min(Camera.zooms.upperBound, z)) }
    @objc private func tap(_ g: UITapGestureRecognizer) { let p = g.location(in: view); if let s = spot(p) { onTap?(s, p) } }
    @objc private func hold(_ g: UILongPressGestureRecognizer) { if g.state == .began, let s = spot(g.location(in: view)) { onHold?(s, g.location(in: view)) } }
    @objc private func twice(_ g: UITapGestureRecognizer) { if let s = spot(g.location(in: view)) { fly(to: Camera(lon: s.lon, lat: s.lat, zoom: min(Camera.zooms.upperBound, scene.cam.zoom * 2.4)), time: 0.5) } }

    func mtkView(_ v: MTKView, drawableSizeWillChange s: CGSize) { wake() }
    func draw(in v: MTKView) {
        let now = CACurrentMediaTime(), dt = min(0.05, now - last); last = now; var busy = false
        if let f = flight { let t = (now - f.start) / f.time; scene.cam = f.from.toward(f.to, t); if t >= 1 { flight = nil }; busy = true }
        if hypot(spin.dx, spin.dy) > 4 { move(spin.dx * dt, spin.dy * dt); let k = pow(0.05, dt); spin.dx *= k; spin.dy *= k; busy = true } else { spin = .zero }
        let goal = wantFlat ? 1.0 : 0; if scene.flat != goal { let step = UIAccessibility.isReduceMotionEnabled ? 1 : dt / 0.9; scene.flat = goal > scene.flat ? min(goal, scene.flat + step) : max(goal, scene.flat - step); busy = true }
        if let r = reveal { let t = (now - r.start) / 1.1; scene.anim = (r.country, r.at.lon, r.at.lat, t * r.size); if t >= 1 { reveal = nil; scene.anim = nil }; busy = true }
        if !replaying { scene.routes = max(0, min(1, (4.2 - scene.cam.zoom) / 1.8)) } // the lines only make sense from far away
        guard let g = GlobeRenderer.shared, v.drawableSize.width > 1, let p = v.currentRenderPassDescriptor, let d = v.currentDrawable, let c = g.queue.makeCommandBuffer() else { return }
        g.encode(scene, p, c, size: v.drawableSize, px: v.contentScaleFactor); c.present(d); c.commit()
        still = busy ? 0 : still + 1; if still > 2 { v.isPaused = true }
    }
}

struct GlobeView: UIViewRepresentable {
    let control: GlobeControl, look: Look, regions: Bool, flat: Bool, states: MTLBuffer?, hops: [Hop], drops: [Drop], label: String
    func makeUIView(context: Context) -> MTKView { control.view }
    func updateUIView(_ v: MTKView, context: Context) { control.set(look: look, regions: regions, flat: flat, states: states, hops: hops, drops: drops); v.accessibilityLabel = label }
    static func dismantleUIView(_ v: MTKView, coordinator: ()) { v.isPaused = true }
}
