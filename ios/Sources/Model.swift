import SwiftUI
import WidgetKit

enum Atlas {
    static let world: World = {
        func d(_ n: String, _ e: String) -> Data { try! Data(contentsOf: Bundle.main.url(forResource: n, withExtension: e)!, options: .mappedIfSafe) }
        return try! World(bin: d("world", "bin"), places: d("places", "json"))
    }()
}
/// Launch options used by the automatic checks.
enum Trial { static func value(_ k: String) -> String? { UserDefaults.standard.string(forKey: k) }; static var on: Bool { value("screen") != nil } }

struct Target: Identifiable, Equatable { let country: Int, region: Int?; var at: Spot? = nil; var id: String { "\(country).\(region ?? -1)" } }

@MainActor final class AppModel: ObservableObject {
    let world = Atlas.world
    @Published var book: Book { didSet { if book != oldValue { refresh(); save() } } }
    @Published private(set) var stats: Stats
    @Published var look: Look { didSet { UserDefaults.standard.set(look.rawValue, forKey: "look"); refresh() } }
    @Published var regions = false { didSet { refresh() } }
    @Published var flat = false
    @Published var chosen: Target? { didSet { refresh() } }
    @Published var scratching: Target?
    @Published var notice: String?
    private(set) var states: MTLBuffer?, hops: [Hop] = [], drops: [Drop] = [] // always change along with something published
    @Published var tab = 0
    private var before: Book?, saving: Task<Void, Never>?, hiding: Task<Void, Never>?
    let globe = GlobeControl()
    private static let file = URL.documentsDirectory.appendingPathComponent("Roamed.json")

    init() {
        var b = (try? Data(contentsOf: Self.file)).flatMap { try? Book.coder.1.decode(Book.self, from: $0) } ?? Book()
        if Trial.value("demo") != nil { b = .sample }
        book = b; stats = Stats(b, Atlas.world); look = Look(rawValue: Trial.value("look") ?? UserDefaults.standard.string(forKey: "look") ?? "") ?? .gold
        refresh()
    }

    private func refresh() {
        stats = Stats(book, world); guard let g = GlobeRenderer.shared else { return }
        states = g.states(book, chosen: chosen?.country); let r = Float.pi / 180
        drops = book.pins.map { Drop(at: [Float($0.lon) * r, Float($0.lat) * r, 13, $0.wish ? 1 : 0], color: look.pin) }
        let home = Spot(lat: book.home.lat, lon: book.home.lon), here = homeCountry
        if look == .night {
            hops = stats.latest.filter { $0.country != here }.flatMap { x -> [Hop] in let a = world.countries[x.country].at; return Hop.curve(home, Spot(lat: a[1], lon: a[0]), 0, 1, look.arc) }
            if !stats.latest.isEmpty { drops.append(Drop(at: [Float(home.lon) * r, Float(home.lat) * r, 11, 0], color: look.arc)) }
        } else { hops = [] }
    }
    var homeCountry: Int? { world.region(lat: book.home.lat, lon: book.home.lon).map { world.regions[$0].c } }

    private func save() {
        guard Trial.value("demo") == nil || Trial.value("keep") != nil else { return }
        saving?.cancel(); let b = book
        saving = Task { try? await Task.sleep(for: .milliseconds(300)); if Task.isCancelled { return }; store(b) }
    }
    private func store(_ b: Book) {
        var b = b; b.saved = Date(); if let d = try? Book.coder.0.encode(b) { do { try d.write(to: Self.file, options: .atomic) } catch { say("Couldn't save your map: \(error.localizedDescription)") } }
    }
    /// Called when the app closes, so nothing waits to be saved and the widget is up to date.
    func settle() {
        saving?.cancel(); if Trial.value("demo") == nil || Trial.value("keep") != nil { store(book) }
        guard GlanceData.folder != nil else { return }
        var s = GlobeScene(); s.look = look; s.states = GlobeRenderer.shared?.states(book, chosen: nil); s.hops = hops; s.radius = 0.96; s.cam = Camera(lon: stats.latest.first.map { world.countries[$0.country].at[0] } ?? 5, lat: 28, zoom: 1)
        let p = GlobeRenderer.shared?.image(s, size: CGSize(width: 420, height: 420), px: 2).flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.85) }
        let d = GlanceData(countries: stats.countries, percent: Int(stats.percent.rounded()), latest: stats.latest.first.map { world.countries[$0.country].n } ?? "", ready: stats.ready.count, look: look, picture: p)
        if d != GlanceData.read() { d.write(); WidgetCenter.shared.reloadAllTimelines() }
    }
    func say(_ s: String, undo b: Book? = nil) {
        notice = s; before = b; hiding?.cancel(); hiding = Task { try? await Task.sleep(for: .seconds(b == nil ? 3 : 6)); if !Task.isCancelled { notice = nil; before = nil } }
        UIAccessibility.post(notification: .announcement, argument: s)
    }
    var canUndo: Bool { before != nil }
    func undo() { if let b = before { book = b }; notice = nil; before = nil }

    // Marking places
    func name(_ t: Target) -> String { t.region.map { world.regions[$0].n } ?? world.countries[t.country].n }
    func mark(_ t: Target) -> Mark? { t.region.map { book.regions[world.regions[$0].r] } ?? book.countries[world.countries[t.country].c] }
    func isOpen(_ t: Target) -> Bool { mark(t)?.scratched ?? false }
    func reveal(_ t: Target, year: Int?) {
        let c = world.countries[t.country]; var b = book
        if let r = t.region { let k = world.regions[r].r; b.regions[k] = Mark(year: year ?? b.regions[k]?.year); if b.countries[c.c] == nil { b.countries[c.c] = Mark(year: year, scratched: false) } }
        else { var m = b.countries[c.c] ?? Mark(); m.scratched = true; m.year = year ?? m.year; b.countries[c.c] = m; b.wish.remove(c.c) }
        book = b
        if t.region == nil { let box = c.b; globe.open(t.country, at: t.at ?? Spot(lat: c.at[1], lon: c.at[0]), size: max(0.05, hypot(box[2] - box[0], box[3] - box[1]) * .pi / 180)) }
    }
    func setYear(_ t: Target, _ y: Int?) { if let r = t.region { book.regions[world.regions[r].r]?.year = y } else { book.countries[world.countries[t.country].c]?.year = y } }
    func remove(_ t: Target) {
        let old = book; if let r = t.region { book.regions[world.regions[r].r] = nil } else { let c = world.countries[t.country].c; book.countries[c] = nil; for r in world.regionsOfCountry[t.country] { book.regions[world.regions[r].r] = nil } }
        say("\(name(t)) covered up again", undo: old)
    }
    func toggleWish(_ i: Int) { let c = world.countries[i].c; if book.wish.contains(c) { book.wish.remove(c) } else { book.wish.insert(c); say("\(world.countries[i].n) is on your bucket list") } }
    func revealAll() { for i in stats.ready { book.countries[world.countries[i].c]?.scratched = true } }

    /// A saved place or trip counts as having been there. The country then waits to be scratched off.
    private func been(_ b: inout Book, _ lat: Double, _ lon: Double, _ date: Date?) -> String? {
        guard let r = world.region(lat: lat, lon: lon) else { return nil }
        let y = date.map { Calendar.current.component(.year, from: $0) }, c = world.countries[world.regions[r].c].c
        if b.countries[c] == nil { b.countries[c] = Mark(year: y, scratched: false) }; if b.regions[world.regions[r].r] == nil { b.regions[world.regions[r].r] = Mark(year: y) }; b.wish.remove(c)
        return c
    }
    func keep(_ pin: Pin) {
        var b = book, p = pin; p.country = world.region(lat: p.lat, lon: p.lon).map { world.countries[world.regions[$0].c].c }; if !p.wish { _ = been(&b, p.lat, p.lon, p.date) }
        if let i = b.pins.firstIndex(where: { $0.id == p.id }) { b.pins[i] = p } else { b.pins.append(p) }; book = b
    }
    func keep(_ trip: Trip) {
        var b = book, t = trip; let past = t.start < Date()
        for i in t.stops.indices { if past { t.stops[i].country = been(&b, t.stops[i].lat, t.stops[i].lon, t.stops[i].date ?? t.start) ?? t.stops[i].country } else { t.stops[i].country = world.region(lat: t.stops[i].lat, lon: t.stops[i].lon).map { world.countries[world.regions[$0].c].c } } }
        if let i = b.trips.firstIndex(where: { $0.id == t.id }) { b.trips[i] = t } else { b.trips.append(t) }; b.trips.sort { $0.start > $1.start }; book = b
    }
    func delete(_ p: Pin) { let o = book; book.pins.removeAll { $0.id == p.id }; say("Pin deleted", undo: o) }
    func delete(_ t: Trip) { let o = book; book.trips.removeAll { $0.id == t.id }; say("Trip deleted", undo: o) }

    func show(_ t: Target) {
        tab = 0; if t.region != nil { regions = true }; chosen = t
        globe.look(at: t.region.map { world.regions[$0].b } ?? world.countries[t.country].b, most: t.region == nil ? 14 : 34)
    }
}

extension Book {
    static var sample: Book {
        var b = Book(); func d(_ s: String) -> Date { ISO8601DateFormatter().date(from: s + "T12:00:00Z")! }
        for (c, y) in [("GBR", 2016), ("ESP", 2018), ("FRA", 2018), ("ITA", 2023), ("MAR", 2019), ("TUR", 2022), ("USA", 2021), ("THA", 2024), ("GRC", 2025), ("EGY", 2017)] { b.countries[c] = Mark(year: y, added: d("\(y)-06-01")) }
        b.countries["PRT"] = Mark(year: 2025, scratched: false, added: d("2025-09-01")); b.wish = ["JPN", "BRA", "NZL"]
        for r in ["greater-london", "nottinghamshire", "cornwall", "derbyshire", "lincolnshire", "edinburgh", "greater-manchester", "north-yorkshire", "gwynedd", "norfolk", "devon", "highland", "kent", "cumbria"] { b.regions["GBR.\(r)"] = Mark(year: 2020) }
        for r in ["ITA.lazio", "ITA.tuscany", "ITA.veneto", "ESP.catalonia", "ESP.balearic-islands"] { b.regions[r] = Mark(year: 2023) }
        b.trips = [Trip(name: "Italy by train", start: d("2023-05-04"), end: d("2023-05-14"), stops: [Stop(name: "Rome", lat: 41.896, lon: 12.483, country: "ITA", date: d("2023-05-04")), Stop(name: "Florence", lat: 43.78, lon: 11.25, country: "ITA", date: d("2023-05-08")), Stop(name: "Venice", lat: 45.439, lon: 12.335, country: "ITA", date: d("2023-05-11"))], note: "Three cities and far too much gelato."),
                   Trip(name: "New York", start: d("2021-12-02"), end: d("2021-12-07"), stops: [Stop(name: "New York", lat: 40.752, lon: -73.982, country: "USA", date: d("2021-12-02"))])]
        b.pins = [Pin(name: "Trevi Fountain", kind: .sight, lat: 41.9009, lon: 12.4833, country: "ITA", date: d("2023-05-05")), Pin(name: "Shibuya", kind: .city, lat: 35.66, lon: 139.70, country: "JPN", wish: true)]
        return b
    }
}
