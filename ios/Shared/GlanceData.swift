import Foundation

/// What the Home Screen widget shows. Shared between the app and the widget.
struct GlanceData: Codable, Equatable {
    var countries: Int, percent: Int, latest: String, ready: Int, look: Look, picture: Data?

    /// Signing services often rename app groups, so ask the signature which one we were given.
    static var folder: URL? {
        #if targetEnvironment(simulator)
        let u = URL(fileURLWithPath: "/tmp/roamed-glance"); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
        #else
        var ids = ["group.uk.co.jzmxl.roamed"]
        if let p = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let d = try? Data(contentsOf: p),
           let a = d.range(of: Data("<?xml".utf8)), let b = d.range(of: Data("</plist>".utf8)),
           let l = try? PropertyListSerialization.propertyList(from: d.subdata(in: a.lowerBound..<b.upperBound), format: nil) as? [String: Any],
           let e = l["Entitlements"] as? [String: Any], let g = e["com.apple.security.application-groups"] as? [String] { ids = g.filter { $0.contains("roamed") } + g + ids }
        return ids.lazy.compactMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }.first
        #endif
    }
    static func read() -> GlanceData? { folder.flatMap { try? Data(contentsOf: $0.appendingPathComponent("glance.json")) }.flatMap { try? JSONDecoder().decode(GlanceData.self, from: $0) } }
    func write() { if let u = Self.folder { try? JSONEncoder().encode(self).write(to: u.appendingPathComponent("glance.json"), options: .atomic) } }
}
