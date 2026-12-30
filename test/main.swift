import Foundation
var bad = 0
func check(_ n: String, _ ok: Bool, _ extra: Any = "") { print(ok ? "ok   \(n)" : "FAIL \(n) \(extra)"); if !ok { bad += 1 } }
let R = URL(fileURLWithPath: CommandLine.arguments[1])
let t0 = Date(), w = try! World(bin: Data(contentsOf: R.appendingPathComponent("world.bin")), places: Data(contentsOf: R.appendingPathComponent("places.json")))
print("loaded in", Date().timeIntervalSince(t0))
func at(_ la: Double, _ lo: Double) -> String { w.region(lat: la, lon: lo).map { "\(w.countries[w.regions[$0].c].n)/\(w.regions[$0].n)" } ?? "sea" }
check("195 countries", w.countries.filter(\.s).count == 195)
for (la, lo, want) in [(52.953, -1.150, "United Kingdom/Nottinghamshire"), (51.5, -0.12, "United Kingdom/Greater London"), (53.48, -2.24, "United Kingdom/Greater Manchester"), (25.197, 55.274, "United Arab Emirates/Dubai"), (35.77, 10.83, "Tunisia/Monastir"), (41.9, 12.49, "Italy/Lazio"), (48.858, 2.294, "France/Île-de-France"), (40.71, -74.0, "United States/New York"), (-33.857, 151.215, "Australia/New South Wales"), (44.95, 34.1, "Ukraine/Crimea"), (4.175, 73.509, "Maldives"), (1.29, 103.85, "Singapore"), (41.902, 12.453, "Vatican City"), (43.73, 7.42, "Monaco"), (36.14, -5.35, "Gibraltar"), (-17.8, 177.4, "Fiji"), (27.15, -13.2, "Western Sahara"), (35.9, 14.5, "Malta"), (22.3, 114.17, "Hong Kong"), (28.29, -16.6, "Spain/Canary Islands")] { let g = at(la, lo); check(want, g.hasPrefix(want), g) }
check("mid Atlantic is sea", at(30, -40) == "sea", at(30, -40))
check("just off Brighton counts", at(50.80, -0.14).contains("East Sussex"), at(50.80, -0.14))
check("city names", w.city(lat: 52.95, lon: -1.15)?.name == "Nottingham" && w.city(lat: 41.39, lon: 2.17)?.name == "Barcelona", w.city(lat: 41.39, lon: 2.17) as Any)
check("London to Tunis is about 1,130 miles", abs(miles(distance(51.5, -0.12, 36.8, 10.18)) - 1130) < 25, miles(distance(51.5, -0.12, 36.8, 10.18)))
let p = route(Spot(lat: 35, lon: 140), Spot(lat: 37, lon: -122), steps: 40); check("Tokyo to San Francisco crosses the Pacific without a jump", zip(p, p.dropFirst()).allSatisfy { abs($0.lon - $1.lon) < 20 } && p.last!.lon > 200, p.last!)
check("search", w.countries[w.search("cote")[safe: 0] ?? 0].n != "" && w.countries[w.search("turkiye").first!].c == "TUR" && w.countries[w.search("paris").first!].c == "FRA")
extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }
// two years of pretend photos: home in Nottingham, a week in Italy, a weekend in Cornwall, one stray in Dubai
var s: [Snap] = []; let d0 = ISO8601DateFormatter().date(from: "2023-01-01T12:00:00Z")!
func day(_ d: Double) -> Date { d0.addingTimeInterval(d * 86400) }
for d in stride(from: 0, to: 700, by: 3) where !(200...208).contains(d) && !(300...303).contains(d) { s.append(Snap(date: day(Double(d)), lat: 52.95 + Double(d % 5) * 0.002, lon: -1.15)) }
for d in 0..<4 { for h in 0..<6 { s.append(Snap(date: day(201 + Double(d) + Double(h) * 0.05), lat: 41.9 + Double(h) * 0.002, lon: 12.48)) } }
for d in 0..<3 { for h in 0..<5 { s.append(Snap(date: day(205 + Double(d) + Double(h) * 0.05), lat: 43.77, lon: 11.25)) } }
s.append(Snap(date: day(204.9), lat: 43.1, lon: 12.39))
for d in 0..<2 { for h in 0..<3 { s.append(Snap(date: day(301 + Double(d) + Double(h) * 0.05), lat: 50.21, lon: -5.48)) } }
s.append(Snap(date: day(500), lat: 25.2, lon: 55.27)); s.append(Snap(date: day(501), lat: 0, lon: 0))
let f = Finder.look(s, w, home: nil)
check("finds home", f.home?.name == "Nottingham", f.home as Any)
check("finds countries", Set(f.countries.map { w.countries[$0.index].c }) == ["GBR", "ITA", "ARE"], f.countries)
check("two trips, newest first", f.trips.count == 2 && f.trips[1].name == "Italy 2023" && f.trips[0].name.hasSuffix("2023"), f.trips.map(\.name))
check("Italy stops are Rome then Florence", f.trips.last?.stops.map(\.name) == ["Rome", "Florence"], f.trips.last?.stops.map(\.name) as Any)
check("a stop between flights stays out of the name", { var x = s; x.append(Snap(date: day(200.7), lat: 50.03, lon: 8.57)); return Finder.look(x, w, home: nil).trips.last?.name == "Italy 2023" }()); check("trip length", f.trips.last?.days == 7, f.trips.last?.days as Any)
var b = Book(); b.home = f.home!; b.trips = f.trips; for c in f.countries { b.countries[w.countries[c.index].c] = Mark(year: 2023, scratched: c.index % 2 == 0) }; b.countries["GRL"] = Mark(year: 2020); b.regions["GBR.cornwall"] = Mark()
let st = Stats(b, w); check("counts", st.countries == 3 && st.territories == 1 && abs(st.percent - 1.54) < 0.01, (st.countries, st.territories))
check("continent totals", st.continents.map(\.total).reduce(0, +) == 195, st.continents); check("next badge", st.next?.need == 5)
let round = try! Book.coder.1.decode(Book.self, from: Book.coder.0.encode(b)); check("backup keeps everything", round.countries.keys == b.countries.keys && round.trips.map(\.stops) .count == 2 && round.home == b.home)
check("old backup opens", (try? Book.coder.1.decode(Book.self, from: Data(#"{"countries":{"FRA":{"scratched":true,"added":"2024-01-01T00:00:00Z","note":""}}}"#.utf8)))?.countries.count == 1)
check("a wrong file is refused", (try? Book.coder.1.decode(Book.self, from: Data(#"{"hello":1}"#.utf8))) == nil)
var m = round; m.merge(b); check("restoring twice changes nothing", m.trips.count == 2 && m.countries.count == 4)
let big = (0..<20000).map { Snap(date: day(Double($0) / 20), lat: 52.9 + Double($0 % 997) * 0.001, lon: -1.3 + Double($0 % 1009) * 0.001) }, t1 = Date(); _ = Finder.look(big, w, home: nil); print("20,000 photos in", Date().timeIntervalSince(t1))
for flat in [false, true] { // a tap has to land on the place that's drawn there
    let c = Camera(lon: 170, lat: 40, zoom: 2); var worst = 0.0
    for (lo, la) in [(170.0, 40.0), (-170, 30), (150, 55), (-179.5, 12)] { let p = c.project(lon: lo, lat: la, flat: flat), q = c.unproject(x: p.x, y: p.y, flat: flat)!; worst = max(worst, abs(Camera.wrap(q.lon - lo)) + abs(q.lat - la)) }
    check("tapping is exact, \(flat ? "flat" : "globe")", worst < 1e-6, worst)
}
let uk = w.countries[w.countryIndex["GBR"]!].b, cam = Camera.looking(at: uk, aspect: 0.9, flat: false); check("flying to the UK frames it", cam.zoom > 5 && cam.zoom < 14, cam)
let mid = Camera(lon: 170, lat: 0, zoom: 8).toward(Camera(lon: -170, lat: 0, zoom: 8), 0.5); check("flights take the short way round and pull back", abs(abs(mid.lon) - 180) < 1 && mid.zoom < 8, mid)
exit(bad == 0 ? 0 : 1)
