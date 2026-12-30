import Foundation

// The map, your travels and the sums. No screens in here, so it can be tested on its own.

struct Country: Codable {
    let c: String, i: String, n: String, k: String, s: Bool, cap: String?, at: [Double], b: [Double], km: Int, ink: Int
    var flag: String { i.unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) }.map(String.init).joined() }
}
struct Region: Codable { let r: String, n: String, c: Int, at: [Double], b: [Double] }
struct City { let name: String, country: Int, lat: Double, lon: Double, people: Int, capital: Bool }
struct Spot: Codable, Hashable { var lat: Double, lon: Double }

final class World {
    let countries: [Country], regions: [Region], cities: [City]
    let bin: Data
    let vertexCount: Int, indexCount: Int, coast: Int, borders: Int, inner: Int, regionRings: Int
    let vertexAt: Int, indexAt: Int, segmentAt: Int
    struct Ring { let id: Int, start: Int, count: Int; var x0 = 0.0, x1 = 0.0, y0 = 0.0, y1 = 0.0 }
    private(set) var rings: [Ring] = []
    private var xs: [Float] = [], ys: [Float] = []
    private(set) var ringsOfRegion: [[Int]], ringsOfCountry: [[Int]], regionsOfCountry: [[Int]]
    let countryIndex: [String: Int], regionIndex: [String: Int]
    private var cityGrid: [Int: [Int]] = [:]

    init(bin: Data, places: Data) throws {
        struct Raw: Decodable { let countries: [Country], regions: [Region], cities: [RawCity] }
        struct RawCity: Decodable {
            let v: City
            init(from d: Decoder) throws {
                var u = try d.unkeyedContainer()
                v = City(name: try u.decode(String.self), country: try u.decode(Int.self), lat: try u.decode(Double.self), lon: try u.decode(Double.self), people: try u.decode(Int.self), capital: try u.decode(Int.self) == 1)
            }
        }
        let raw = try JSONDecoder().decode(Raw.self, from: places)
        countries = raw.countries; regions = raw.regions; cities = raw.cities.map(\.v)
        self.bin = bin
        var h: [Int] = []
        bin.withUnsafeBytes { p in for k in 0..<10 { h.append(Int(UInt32(littleEndian: p.loadUnaligned(fromByteOffset: k * 4, as: UInt32.self)))) } }
        guard h[0] == 0x524f414d else { throw CocoaError(.fileReadCorruptFile) }
        vertexCount = h[1]; indexCount = h[2]; coast = h[4]; borders = h[5]; inner = h[6]; regionRings = h[7]
        vertexAt = 40; indexAt = vertexAt + h[1] * 6; segmentAt = indexAt + h[2] * 4
        let ringAt = segmentAt + (h[4] + h[5] + h[6]) * 8, pointAt = ringAt + h[8] * 8, np = h[9]
        ringsOfRegion = Array(repeating: [], count: raw.regions.count); ringsOfCountry = Array(repeating: [], count: raw.countries.count)
        regionsOfCountry = Array(repeating: [], count: raw.countries.count)
        countryIndex = Dictionary(uniqueKeysWithValues: raw.countries.enumerated().map { ($1.c, $0) })
        regionIndex = Dictionary(uniqueKeysWithValues: raw.regions.enumerated().map { ($1.r, $0) })
        for (i, r) in raw.regions.enumerated() { regionsOfCountry[r.c].append(i) }
        xs.reserveCapacity(np); ys.reserveCapacity(np)
        bin.withUnsafeBytes { p in
            for k in 0..<np {
                xs.append(Float(Int16(littleEndian: p.loadUnaligned(fromByteOffset: pointAt + k * 4, as: Int16.self))) / 32767 * 180)
                ys.append(Float(Int16(littleEndian: p.loadUnaligned(fromByteOffset: pointAt + k * 4 + 2, as: Int16.self))) / 32767 * 90)
            }
            for k in 0..<h[8] {
                let s = Int(UInt32(littleEndian: p.loadUnaligned(fromByteOffset: ringAt + k * 8, as: UInt32.self)))
                let id = Int(UInt16(littleEndian: p.loadUnaligned(fromByteOffset: ringAt + k * 8 + 4, as: UInt16.self)))
                let n = Int(UInt16(littleEndian: p.loadUnaligned(fromByteOffset: ringAt + k * 8 + 6, as: UInt16.self)))
                rings.append(Ring(id: id, start: s, count: n))
            }
        }
        for k in rings.indices {
            let r = rings[k], x = xs[r.start..<r.start + r.count], y = ys[r.start..<r.start + r.count]
            rings[k].x0 = Double(x.min()!); rings[k].x1 = Double(x.max()!); rings[k].y0 = Double(y.min()!); rings[k].y1 = Double(y.max()!)
            if k < h[7] { ringsOfRegion[r.id].append(k) } else { ringsOfCountry[r.id].append(k) }
        }
        for (i, c) in cities.enumerated() { cityGrid[Self.cell(c.lat, c.lon), default: []].append(i) }
    }

    func points(_ ring: Int) -> [(lon: Double, lat: Double)] {
        let r = rings[ring]; return (r.start..<r.start + r.count).map { (Double(xs[$0]), Double(ys[$0])) }
    }

    /// Which region is here? Near a coast it looks a little way out to sea as well.
    func region(lat: Double, lon: Double, reach: Double = 0.12) -> Int? {
        if distance(lat, lon, 41.9033, 12.4534) < 0.5, let v = countryIndex["VAT"] { return regionsOfCountry[v].first } // too small for its own outline
        let x = Float(lon), y = Float(lat)
        for (i, list) in ringsOfRegion.enumerated() {
            var inside = false
            for k in list {
                let r = rings[k]; if lat < r.y0 || lat > r.y1 || lon < r.x0 || lon > r.x1 { continue }
                var j = r.start + r.count - 1
                for i in r.start..<r.start + r.count {
                    if (ys[i] > y) != (ys[j] > y), x < (xs[j] - xs[i]) * (y - ys[i]) / (ys[j] - ys[i]) + xs[i] { inside.toggle() }
                    j = i
                }
            }
            if inside { return i }
        }
        guard reach > 0 else { return nil }
        let w = max(0.05, cos(lat * .pi / 180)); var best = reach * reach, found: Int?
        for k in 0..<regionRings {
            let r = rings[k]; if lat < r.y0 - reach || lat > r.y1 + reach || lon < r.x0 - reach / w || lon > r.x1 + reach / w { continue }
            var j = r.start + r.count - 1
            for i in r.start..<r.start + r.count { // distance to each edge
                let ax = (Double(xs[j]) - lon) * w, ay = Double(ys[j]) - lat, bx = (Double(xs[i]) - lon) * w, by = Double(ys[i]) - lat
                let dx = bx - ax, dy = by - ay, l = dx * dx + dy * dy, t = l > 0 ? max(0, min(1, -(ax * dx + ay * dy) / l)) : 0
                let px = ax + t * dx, py = ay + t * dy, d = px * px + py * py
                if d < best { best = d; found = r.id }
                j = i
            }
        }
        return found
    }

    private static func cell(_ lat: Double, _ lon: Double) -> Int { Int(floor(lat + 90)) * 1000 + (Int(floor(lon + 180)) + 360) % 360 }
    /// The best-known town nearby.
    func city(lat: Double, lon: Double, within km: Double = 45) -> City? {
        var best: City?, score = 0.0
        let across = min(8, Int(ceil(km / 111 / max(0.1, cos(lat * .pi / 180)))))
        for dy in -1...1 { for dx in -across...across {
            for i in cityGrid[Self.cell(lat + Double(dy), lon + Double(dx))] ?? [] {
                let c = cities[i], d = distance(lat, lon, c.lat, c.lon); if d > km { continue }
                let s = (1 - d / km) * 3 + log10(Double(max(1000, c.people))) * 0.35; if s > score { score = s; best = c }
            }
        } }
        return best
    }
    func search(_ q: String) -> [Int] {
        let q = plain(q); if q.isEmpty { return Array(countries.indices).sorted { countries[$0].n.localizedCompare(countries[$1].n) == .orderedAscending } }
        return countries.indices.filter { plain(countries[$0].n).contains(q) || plain(countries[$0].cap ?? "").hasPrefix(q) }.sorted { a, b in
            let x = plain(countries[a].n).hasPrefix(q), y = plain(countries[b].n).hasPrefix(q); return x != y ? x : countries[a].n < countries[b].n }
    }
}

func plain(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).trimmingCharacters(in: .whitespaces) }

/// Kilometres between two places, over the ground.
func distance(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
    let r = Double.pi / 180, u = sin((c - a) * r / 2), v = sin((d - b) * r / 2)
    return 12742 * asin(min(1, sqrt(u * u + cos(a * r) * cos(c * r) * v * v)))
}
func miles(_ km: Double) -> Int { Int((km * 0.621371).rounded()) }

/// Points along the shortest route, with the longitude kept continuous so it never jumps across the map.
func route(_ a: Spot, _ b: Spot, steps: Int) -> [Spot] {
    let r = Double.pi / 180, d = distance(a.lat, a.lon, b.lat, b.lon) / 6371; if d < 1e-6 { return [a, b] }
    var out: [Spot] = []
    for k in 0...steps {
        let t = Double(k) / Double(steps), p = sin((1 - t) * d) / sin(d), q = sin(t * d) / sin(d)
        let x = p * cos(a.lat * r) * cos(a.lon * r) + q * cos(b.lat * r) * cos(b.lon * r), y = p * cos(a.lat * r) * sin(a.lon * r) + q * cos(b.lat * r) * sin(b.lon * r), z = p * sin(a.lat * r) + q * sin(b.lat * r)
        var lon = atan2(y, x) / r
        if let l = out.last { while lon - l.lon > 180 { lon -= 360 }; while lon - l.lon < -180 { lon += 360 } }
        out.append(Spot(lat: atan2(z, sqrt(x * x + y * y)) / r, lon: lon))
    }
    return out
}

// MARK: Your travels

struct Mark: Codable, Equatable { var year: Int?, scratched = true, added = Date(), note = "" }

enum PinKind: String, Codable, CaseIterable, Identifiable {
    case city, food, stay, sight, beach, other
    var id: String { rawValue }
    var name: String { ["city": "City or town", "food": "Food and drink", "stay": "Hotel or stay", "sight": "Sight", "beach": "Beach or nature", "other": "Something else"][rawValue]! }
    var icon: String { ["city": "building.2.fill", "food": "fork.knife", "stay": "bed.double.fill", "sight": "camera.fill", "beach": "beach.umbrella.fill", "other": "mappin"][rawValue]! }
}
struct Pin: Codable, Identifiable, Equatable {
    var id = UUID(), name = "", kind = PinKind.city, lat = 0.0, lon = 0.0, country: String?, note = "", date: Date?, wish = false
}
struct Stop: Codable, Identifiable, Equatable { var id = UUID(), name = "", lat = 0.0, lon = 0.0, country: String?, date: Date? }
struct Trip: Codable, Identifiable, Equatable { var id = UUID(), name = "", start = Date(), end = Date(), stops: [Stop] = [], note = "" }
struct Home: Codable, Equatable { var name = "London", lat = 51.507, lon = -0.128 }

struct Book: Codable, Equatable {
    var countries: [String: Mark] = [:], regions: [String: Mark] = [:], wish: Set<String> = [], pins: [Pin] = [], trips: [Trip] = [], home = Home(), saved = Date()
    init() {}
    init(from d: Decoder) throws { // a backup from any version opens, even if parts are missing
        let c = try d.container(keyedBy: CodingKeys.self)
        guard c.contains(.countries) else { throw CocoaError(.fileReadCorruptFile) }
        countries = try c.decode([String: Mark].self, forKey: .countries)
        regions = try c.decodeIfPresent([String: Mark].self, forKey: .regions) ?? [:]; wish = try c.decodeIfPresent(Set<String>.self, forKey: .wish) ?? []
        pins = try c.decodeIfPresent([Pin].self, forKey: .pins) ?? []; trips = try c.decodeIfPresent([Trip].self, forKey: .trips) ?? []
        home = try c.decodeIfPresent(Home.self, forKey: .home) ?? Home(); saved = try c.decodeIfPresent(Date.self, forKey: .saved) ?? Date()
    }
    static let coder: (JSONEncoder, JSONDecoder) = { let e = JSONEncoder(), d = JSONDecoder(); e.dateEncodingStrategy = .iso8601; d.dateDecodingStrategy = .iso8601; e.outputFormatting = [.prettyPrinted, .sortedKeys]; return (e, d) }()

    /// Adds another book to this one and never removes anything.
    mutating func merge(_ o: Book) {
        countries.merge(o.countries) { a, b in Mark(year: a.year ?? b.year, scratched: a.scratched || b.scratched, added: min(a.added, b.added), note: a.note.isEmpty ? b.note : a.note) }
        regions.merge(o.regions) { a, _ in a }; wish.formUnion(o.wish)
        let p = Set(pins.map(\.id)), t = Set(trips.map(\.id)); pins += o.pins.filter { !p.contains($0.id) }; trips += o.trips.filter { !t.contains($0.id) }
    }
}

extension Trip {
    /// Home, every stop, then home again.
    func path(_ home: Home) -> [Spot] { stops.isEmpty ? [] : [Spot(lat: home.lat, lon: home.lon)] + stops.map { Spot(lat: $0.lat, lon: $0.lon) } + [Spot(lat: home.lat, lon: home.lon)] }
    func km(_ home: Home) -> Double { let p = path(home); return zip(p, p.dropFirst()).reduce(0) { $0 + distance($1.0.lat, $1.0.lon, $1.1.lat, $1.1.lon) } }
    var days: Int { max(1, (Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: start), to: Calendar.current.startOfDay(for: end)).day ?? 0) + 1) }
}

struct Badge: Identifiable { let id: String, name: String, detail: String, icon: String, have: Int, need: Int; var done: Bool { have >= need } }

struct Stats {
    struct Been { let country: Int, year: Int? }
    struct Land { let name: String, have: Int, total: Int }
    let countries: Int, territories: Int, percent: Double, ready: [Int], continents: [Land], regions: Int, tripKm: Double, returnKm: Double, furthest: (country: Int, km: Double)?
    let latest: [Been], newest: Been?, badges: [Badge]

    init(_ b: Book, _ w: World) {
        let v = b.countries.compactMap { k, m in w.countryIndex[k].map { (i: $0, m: m) } }
        let sov = v.filter { w.countries[$0.i].s }
        countries = sov.count; territories = v.count - sov.count; percent = Double(sov.count) / 195 * 100
        ready = v.filter { !$0.m.scratched }.map(\.i).sorted { w.countries[$0].n < w.countries[$1].n }
        let names = ["Africa", "Asia", "Europe", "North America", "South America", "Oceania"]
        continents = names.map { n in Land(name: n, have: sov.filter { w.countries[$0.i].k == n }.count, total: w.countries.filter { $0.s && $0.k == n }.count) }
        regions = b.regions.count
        tripKm = b.trips.reduce(0) { $0 + $1.km(b.home) }
        let away = v.map { x -> (country: Int, km: Double) in let a = w.countries[x.i].at; return (x.i, distance(b.home.lat, b.home.lon, a[1], a[0])) }
        let homeAt = w.region(lat: b.home.lat, lon: b.home.lon).map { w.regions[$0].c }
        returnKm = away.filter { $0.country != homeAt }.reduce(0) { $0 + $1.km * 2 }
        furthest = away.filter { $0.country != homeAt }.max { $0.km < $1.km }
        latest = v.sorted { ($0.m.year ?? 0, $0.m.added) > ($1.m.year ?? 0, $1.m.added) }.map { Been(country: $0.i, year: $0.m.year) }
        newest = latest.first { b.countries[w.countries[$0.country].c]?.scratched ?? false }
        let seen = continents.filter { $0.have > 0 }.count, n = sov.count
        let years = Set(v.compactMap(\.m.year)).count, south = v.contains { w.countries[$0.i].at[1] < 0 } ? 1 : 0, north = v.contains { w.countries[$0.i].at[1] > 0 } ? 1 : 0
        let uk = b.regions.keys.filter { $0.hasPrefix("GBR.") }.count, mi = miles(tripKm)
        var l: [Badge] = [Badge(id: "first", name: "First scratch", detail: "Scratch off a country", icon: "sparkles", have: n, need: 1)]
        for (k, t) in [(5, "High five"), (10, "Double figures"), (25, "Quarter century"), (50, "Fifty up"), (100, "Centurion")] { l.append(Badge(id: "c\(k)", name: t, detail: "Visit \(k) countries", icon: "globe.europe.africa.fill", have: n, need: k)) }
        l += [Badge(id: "k3", name: "Three corners", detail: "Visit 3 continents", icon: "map.fill", have: seen, need: 3),
              Badge(id: "k6", name: "All six", detail: "Visit every continent people live on", icon: "crown.fill", have: seen, need: 6),
              Badge(id: "eq", name: "Both halves", detail: "Visit north and south of the equator", icon: "circle.lefthalf.filled", have: north + south, need: 2),
              Badge(id: "uk", name: "Round Britain", detail: "Tick off 20 UK counties", icon: "tram.fill", have: uk, need: 20),
              Badge(id: "r50", name: "Detail person", detail: "Tick off 50 regions anywhere", icon: "square.grid.3x3.fill", have: b.regions.count, need: 50),
              Badge(id: "t1", name: "On the road", detail: "Save your first trip", icon: "suitcase.fill", have: b.trips.count, need: 1),
              Badge(id: "t10", name: "Frequent flyer", detail: "Save 10 trips", icon: "airplane", have: b.trips.count, need: 10),
              Badge(id: "rtw", name: "Round the world", detail: "Travel 24,901 miles on saved trips", icon: "arrow.triangle.2.circlepath", have: mi, need: 24901),
              Badge(id: "p25", name: "Pin collector", detail: "Drop 25 pins", icon: "mappin.and.ellipse", have: b.pins.filter { !$0.wish }.count, need: 25),
              Badge(id: "y5", name: "Five years running", detail: "Visit countries in 5 different years", icon: "calendar", have: years, need: 5)]
        badges = l
    }
    var next: Badge? { badges.filter { $0.id.hasPrefix("c") || $0.id == "first" }.first { !$0.done } }
}

// MARK: Working out trips from photos

struct Snap { let date: Date, lat: Double, lon: Double }
struct Found {
    struct Place { let index: Int, photos: Int, first: Date, days: Int }
    var countries: [Place] = [], regions: [Place] = [], trips: [Trip] = [], home: Home?, looked = 0
}

enum Finder {
    static func look(_ all: [Snap], _ w: World, home given: Home?, progress: ((Double) -> Void)? = nil) -> Found {
        var out = Found(); out.looked = all.count
        let snaps = all.filter { abs($0.lat) > 0.001 || abs($0.lon) > 0.001 }.sorted { $0.date < $1.date }
        let cal = Calendar(identifier: .gregorian)
        // Most photos are taken in the same few places, so remember answers for each square kilometre or so.
        var memo: [Int: Int] = [:], at: [Int?] = []; at.reserveCapacity(snaps.count)
        for (k, s) in snaps.enumerated() {
            let key = Int((s.lat + 90) * 100) * 100_000 + Int((s.lon + 180) * 100)
            if let r = memo[key] { at.append(r < 0 ? nil : r) } else { let r = w.region(lat: s.lat, lon: s.lon); memo[key] = r ?? -1; at.append(r) }
            if k % 500 == 0 { progress?(Double(k) / Double(max(1, snaps.count)) * 0.8) }
        }
        var c: [Int: (Int, Date, Set<Date>)] = [:], r: [Int: (Int, Date, Set<Date>)] = [:]
        for (s, a) in zip(snaps, at) { guard let a else { continue }; let day = cal.startOfDay(for: s.date), k = w.regions[a].c
            c[k, default: (0, s.date, [])].0 += 1; c[k]!.2.insert(day); r[a, default: (0, s.date, [])].0 += 1; r[a]!.2.insert(day) }
        out.countries = c.map { Found.Place(index: $0, photos: $1.0, first: $1.1, days: $1.2.count) }.sorted { $0.first < $1.first }
        out.regions = r.map { Found.Place(index: $0, photos: $1.0, first: $1.1, days: $1.2.count) }.sorted { $0.photos > $1.photos }
        // Home is where photos turn up on the most separate days.
        var spots: [Int: (Set<Date>, Double, Double, Int)] = [:]
        for s in snaps { let k = Int((s.lat + 90) * 5) * 10_000 + Int((s.lon + 180) * 5); var v = spots[k] ?? ([], 0, 0, 0); v.0.insert(cal.startOfDay(for: s.date)); v.1 += s.lat; v.2 += s.lon; v.3 += 1; spots[k] = v }
        if let b = spots.values.max(by: { $0.0.count < $1.0.count }), b.0.count >= 10 {
            let la = b.1 / Double(b.3), lo = b.2 / Double(b.3); out.home = Home(name: w.city(lat: la, lon: lo)?.name ?? w.region(lat: la, lon: lo).map { w.regions[$0].n } ?? "Home", lat: la, lon: lo)
        }
        guard let home = given ?? out.home else { progress?(1); return out }
        // A trip is a run of photos well away from home, with no gap of more than four days.
        var run: [Int] = [], runs: [[Int]] = []
        func close() { if run.count >= 4 { runs.append(run) }; run = [] }
        for (k, s) in snaps.enumerated() {
            if distance(s.lat, s.lon, home.lat, home.lon) < 80 { close(); continue }
            if let l = run.last, s.date.timeIntervalSince(snaps[l].date) > 4 * 86400 { close() }
            run.append(k)
        }
        close()
        let homeCountry = w.region(lat: home.lat, lon: home.lon).map { w.regions[$0].c }
        for g in runs {
            let a = snaps[g.first!].date, z = snaps[g.last!].date, abroad = g.contains { at[$0].map { w.regions[$0].c != homeCountry } ?? false }
            if !abroad && cal.startOfDay(for: a) == cal.startOfDay(for: z) { continue } // a day out isn't a trip
            var stops: [(Stop, Int)] = []
            for k in g {
                let s = snaps[k]; guard let reg = at[k] else { continue }; let co = w.regions[reg].c
                if let l = stops.last, distance(l.0.lat, l.0.lon, s.lat, s.lon) < 30, l.0.country == w.countries[co].c { stops[stops.count - 1].1 += 1; continue }
                let t = w.city(lat: s.lat, lon: s.lon), same = t.map { $0.country == co } ?? false, name = same ? t!.name : w.regions[reg].n
                if let l = stops.last, l.0.name == name { stops[stops.count - 1].1 += 1; continue }
                stops.append((Stop(name: name, lat: same ? t!.lat : s.lat, lon: same ? t!.lon : s.lon, country: w.countries[co].c, date: s.date), 1))
            }
            let most = stops.map(\.1).max() ?? 0; var keep: [Stop] = []
            for s in stops where s.1 >= min(3, most) { if keep.last?.name != s.0.name { keep.append(s.0) } }
            if keep.isEmpty { continue }
            var tally: [String: Int] = [:]; let stayed = Set(keep.map(\.country)); for s in stops where stayed.contains(s.0.country) { tally[s.0.country ?? "", default: 0] += s.1 }
            let abroadCodes = tally.keys.filter { w.countryIndex[$0] != homeCountry }.sorted { tally[$0]! > tally[$1]! }
            let names = abroadCodes.isEmpty ? [stops.max { $0.1 < $1.1 }!.0.name] : abroadCodes.prefix(2).compactMap { w.countryIndex[$0].map { w.countries[$0].n } }
            out.trips.append(Trip(name: names.joined(separator: " and ") + " " + String(cal.component(.year, from: a)), start: a, end: z, stops: keep))
        }
        out.trips.reverse(); progress?(1)
        return out
    }
}
