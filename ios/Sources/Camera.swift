import Foundation

/// Where the map is looking. The same sums are done in Globe.metal, so keep the two in step.
struct Camera: Equatable {
    var lon = 5.0, lat = 34.0, zoom = 1.0
    static let zooms = 0.85...70.0
    private static let r = Double.pi / 180
    static func mill(_ lat: Double) -> Double { 1.25 * log(tan(.pi / 4 + 0.4 * lat * r)) }
    static func unmill(_ y: Double) -> Double { (2.5 * atan(exp(0.8 * y)) - 0.625 * .pi) / r }
    static func wrap(_ d: Double) -> Double { var x = d.truncatingRemainder(dividingBy: 360); if x > 180 { x -= 360 }; if x < -180 { x += 360 }; return x }

    /// To map units, where 1 is the globe's radius. `front` is false on the far side.
    func project(lon l: Double, lat p: Double, flat: Bool, height h: Double = 0) -> (x: Double, y: Double, front: Bool) {
        let r = Self.r
        if flat { return (Self.wrap(l - lon) * r, Self.mill(max(-89, min(89, p))) - Self.mill(lat) + h, true) }
        let d = (l - lon) * r, a = p * r, b = lat * r, k = 1 + h
        return (cos(a) * sin(d) * k, (cos(b) * sin(a) - sin(b) * cos(a) * cos(d)) * k, sin(b) * sin(a) + cos(b) * cos(a) * cos(d) > 0)
    }
    func unproject(x: Double, y: Double, flat: Bool) -> (lon: Double, lat: Double)? {
        let r = Self.r
        if flat { let l = Self.unmill(y + Self.mill(lat)); return abs(l) < 89.9 ? (Self.wrap(lon + x / r), l) : nil }
        let q = x * x + y * y; if q > 1 { return nil }; let z = sqrt(1 - q), b = lat * r
        return (Self.wrap(lon + atan2(x, z * cos(b) - y * sin(b)) / r), asin(max(-1, min(1, z * sin(b) + y * cos(b)))) / r)
    }
    /// Looks straight at a box of [west, south, east, north].
    static func looking(at b: [Double], aspect: Double, flat: Bool, most: Double = 40) -> Camera {
        let la = max(-80, min(80, (b[1] + b[3]) / 2)), w = max(0.02, (b[2] - b[0]) * r * (flat ? 1 : cos(la * r))), h = max(0.02, (b[3] - b[1]) * r)
        return Camera(lon: wrap((b[0] + b[2]) / 2), lat: la, zoom: max(1, min(most, min(1.55 / w, 1.55 / h * max(0.6, min(1.3, 1 / aspect))))))
    }
    static func ease(_ t: Double) -> Double { let t = max(0, min(1, t)); return t * t * (3 - 2 * t) }
    func toward(_ o: Camera, _ t: Double, dip: Bool = true) -> Camera {
        let e = Self.ease(t), far = min(1, hypot(Self.wrap(o.lon - lon), o.lat - lat) / 60), low = min(zoom, o.zoom), z = exp(log(zoom) + (log(o.zoom) - log(zoom)) * e)
        // Pull back a little in the middle of a long move, so you can see where you're going.
        let d = dip ? sin(e * .pi) * far * max(0, log(low / 1.1)) : 0
        return Camera(lon: Self.wrap(lon + Self.wrap(o.lon - lon) * e), lat: lat + (o.lat - lat) * e, zoom: z * exp(-d))
    }
}
