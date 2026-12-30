import Photos
import SwiftUI

/// Reads where and when photos were taken, on the phone, and suggests what to add.
struct PhotoScan: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; @Environment(\.dismiss) private var dismiss
    private enum Step { case ask, looking, denied, done }
    @State private var step = Step.ask; @State private var share = 0.0; @State private var found = Found(); @State private var countries = Set<Int>(); @State private var trips = Set<UUID>(); @State private var useRegions = true; @State private var useHome = false; @State private var limited = false
    var body: some View {
        NavigationStack {
            Page(title: "Find my trips") {
                switch step {
                case .ask:
                    Image(systemName: "photo.stack").font(.system(size: 52)).foregroundStyle(look.accent).padding(.vertical, 12)
                    Text("Roamed looks at the date and place saved with each photo and works out where you've been. You choose what goes on your map.").font(look.font(19))
                    Text("This happens on your phone and nothing is uploaded. Photos without a location are skipped, so you may need to add older trips yourself.").foregroundStyle(look.soft)
                    Button("Look through my photos") { Task { await start() } }.buttonStyle(MainButton()).padding(.top, 8)
                case .looking:
                    VStack(alignment: .leading, spacing: 14) { Text("Looking through your photos").font(look.font(20, bold: true)); ProgressView(value: share).tint(look.accent); Text("A big library can take a minute.").foregroundStyle(look.soft) }.padding(.vertical, 30)
                case .denied:
                    Text("Roamed can't see your photos").font(look.font(20, bold: true)); Text("Allow access in Settings, then come back and try again.").foregroundStyle(look.soft)
                    Button("Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }.buttonStyle(MainButton())
                case .done: results
                }
            }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }.interactiveDismissDisabled(step == .looking).onAppear { if Trial.value("screen") == "photos" { demo() } }
    }
    @ViewBuilder private var results: some View {
        let fresh = found.countries.filter { app.book.countries[app.world.countries[$0.index].c] == nil }, newTrips = found.trips.filter { !has($0) }
        if limited { Text("Roamed can only see the photos you picked. Allow all photos in Settings to find everything.").foregroundStyle(look.soft) }
        if fresh.isEmpty && newTrips.isEmpty { Text(found.countries.isEmpty ? "None of your \(found.looked.formatted()) photos has a location saved. You can still scratch countries off by hand." : "Nothing new. Everywhere in your photos is already on your map.").font(look.font(19)) }
        else {
            Text("Found in \(found.looked.formatted()) photos").foregroundStyle(look.soft)
            if !fresh.isEmpty {
                Heading("Countries")
                VStack(spacing: 0) { ForEach(fresh, id: \.index) { p in let c = app.world.countries[p.index]; tick("\(c.flag)  \(c.n)", "\(p.photos.formatted()) \(p.photos == 1 ? "photo" : "photos") over \(p.days) \(p.days == 1 ? "day" : "days"), from \(String(year(p.first)))", countries.contains(p.index)) { countries.formSymmetricDifference([p.index]) } } }
                Text("Places with only a photo or two start unticked, as they may be airport stops.").font(look.font(15)).foregroundStyle(look.soft)
            }
            if !newTrips.isEmpty { Heading("Trips"); VStack(spacing: 0) { ForEach(newTrips) { t in tick(t.name, "\(t.start.formatted(date: .abbreviated, time: .omitted)): \(t.stops.map(\.name).joined(separator: ", "))", trips.contains(t.id)) { trips.formSymmetricDifference([t.id]) } } } }
            Card {
                Toggle("Mark \(found.regions.count) regions and counties too", isOn: $useRegions).tint(look.accent).frame(minHeight: 40)
                if let h = found.home, distance(h.lat, h.lon, app.book.home.lat, app.book.home.lon) > 40 { Divider().overlay(look.raised); Toggle("Set home to \(h.name)", isOn: $useHome).tint(look.accent).frame(minHeight: 40) }
            }
            Button("Add to my map") { add() }.buttonStyle(MainButton()).disabled(countries.isEmpty && trips.isEmpty && !useRegions)
        }
    }
    private func year(_ d: Date) -> Int { Calendar.current.component(.year, from: d) }
    private func has(_ t: Trip) -> Bool { app.book.trips.contains { $0.start < t.end && $0.end > t.start } }
    private func tick(_ a: String, _ b: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { HStack(spacing: 12) { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22)).foregroundStyle(on ? look.accent : look.soft); VStack(alignment: .leading, spacing: 1) { Text(a).font(look.font(18, bold: true)).multilineTextAlignment(.leading); Text(b).font(look.font(15)).foregroundStyle(look.soft).multilineTextAlignment(.leading).lineLimit(3) }; Spacer(minLength: 0) }.padding(.vertical, 9).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func start() async {
        let a = await PHPhotoLibrary.requestAuthorization(for: .readWrite); guard a == .authorized || a == .limited else { step = .denied; return }
        limited = a == .limited; step = .looking; let w = app.world, h = app.book.home == Home() ? nil : app.book.home
        let f = await Task.detached(priority: .userInitiated) { () -> Found in
            let o = PHFetchOptions(); o.includeAssetSourceTypes = [.typeUserLibrary]; let all = PHAsset.fetchAssets(with: o), n = max(1, all.count); var s: [Snap] = []; s.reserveCapacity(all.count)
            all.enumerateObjects { p, i, _ in if let c = p.location?.coordinate, let d = p.creationDate { s.append(Snap(date: d, lat: c.latitude, lon: c.longitude)) }; if i % 400 == 0 { let x = Double(i) / Double(n) * 0.7; Task { @MainActor in share = x } } }
            var r = Finder.look(s, w, home: h) { p in Task { @MainActor in share = 0.7 + p * 0.3 } }; r.looked = all.count; return r
        }.value
        finish(f)
    }
    private func finish(_ f: Found) { found = f; countries = Set(f.countries.filter { $0.photos > 2 }.map(\.index)); trips = Set(f.trips.map(\.id)); useHome = f.home != nil && app.book.home == Home(); step = .done }
    private func add() {
        let old = app.book; var b = old, n = 0; let w = app.world, picked = found.trips.filter { trips.contains($0.id) && !has($0) }
        if useHome, let h = found.home { b.home = h }
        for p in found.countries where countries.contains(p.index) { let c = w.countries[p.index].c; if b.countries[c] == nil { b.countries[c] = Mark(year: year(p.first), scratched: false); n += 1 } }
        if useRegions { for p in found.regions where b.countries[w.countries[w.regions[p.index].c].c] != nil { let r = w.regions[p.index].r; if b.regions[r] == nil { b.regions[r] = Mark(year: year(p.first)) } } }
        b.trips = (b.trips + picked).sorted { $0.start > $1.start }; app.book = b; app.tab = 0; app.say(n > 0 ? "\(n) \(n == 1 ? "country" : "countries") ready to scratch" : "Added to your map", undo: old); dismiss()
    }
    /// Pretend photos for the automatic checks.
    private func demo() {
        let d0 = ISO8601DateFormatter().date(from: "2024-01-01T12:00:00Z")!; var s: [Snap] = []; func d(_ x: Double) -> Date { d0.addingTimeInterval(x * 86400) }
        for k in stride(from: 0.0, to: 600, by: 2) where !(100...110).contains(k) && !(300...306).contains(k) { s.append(Snap(date: d(k), lat: 51.51, lon: -0.12)) }
        for k in 0..<60 { let t = Double(k); s.append(Snap(date: d(101 + t / 8), lat: k < 30 ? 38.72 : 41.15, lon: k < 30 ? -9.14 : -8.61)) }; for k in 0..<40 { s.append(Snap(date: d(301 + Double(k) / 10), lat: 50.08, lon: 14.43)) }; s.append(Snap(date: d(300.8), lat: 50.03, lon: 8.57)); finish(Finder.look(s, app.world, home: nil))
    }
}
