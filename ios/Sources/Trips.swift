import Photos
import SwiftUI

struct TripsScreen: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look
    @State private var new: Trip?; @State private var scanning = false; @State private var path: [UUID] = []
    var body: some View {
        NavigationStack(path: $path) {
            Page(title: "Trips") {
                if !app.book.trips.isEmpty { HStack { Text("\(app.book.trips.count) \(app.book.trips.count == 1 ? "trip" : "trips")"); Spacer(); Text("\(miles(app.stats.tripKm).formatted()) miles").foregroundStyle(look.second) }.font(look.font(20, bold: true)) }
                else { Text("Save a trip to see it fly across the map, with your photos from each stop.").foregroundStyle(look.soft) }
                HStack(spacing: 10) { Button { new = Trip() } label: { Label("New trip", systemImage: "plus") }.buttonStyle(MainButton()); Button { scanning = true } label: { Label("From Photos", systemImage: "photo.stack") }.buttonStyle(MainButton(quiet: true)) }
                ForEach(app.book.trips) { t in NavigationLink(value: t.id) { TripRow(trip: t) }.buttonStyle(.plain) }
            }.navigationDestination(for: UUID.self) { TripScreen(id: $0) }
        }
        .sheet(item: $new) { TripEditor(trip: $0, new: true) }.sheet(isPresented: $scanning) { PhotoScan() }
        .onAppear { if ["trip", "replay", "video"].contains(Trial.value("screen") ?? ""), path.isEmpty, let t = app.book.trips.last(where: { $0.name.hasPrefix("Italy") }) { path = [t.id] }; if Trial.value("screen") == "newtrip" { new = app.book.trips.first } }
    }
}
private func span(_ t: Trip) -> String { let f = Date.IntervalFormatStyle(date: .abbreviated, time: .omitted); return Calendar.current.isDate(t.start, inSameDayAs: t.end) ? t.start.formatted(date: .abbreviated, time: .omitted) : f.format(t.start..<max(t.end, t.start.addingTimeInterval(1))) }

struct TripRow: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; let trip: Trip
    var body: some View {
        var seen = Set<String>(); let flags = trip.stops.compactMap(\.country).filter { seen.insert($0).inserted }.compactMap { app.world.countryIndex[$0] }.map { app.world.countries[$0].flag }.joined(separator: " ")
        return Card {
            HStack(alignment: .firstTextBaseline) { Text(trip.name).font(look.font(21, bold: true)).multilineTextAlignment(.leading); Spacer(); Text(flags) }
            Text(trip.stops.map(\.name).joined(separator: " → ")).foregroundStyle(look.second).lineLimit(2).multilineTextAlignment(.leading)
            HStack { Text(span(trip)); Spacer(); Text("\(miles(trip.km(app.book.home)).formatted()) miles") }.font(look.font(15)).foregroundStyle(look.soft)
        }.contentShape(Rectangle())
    }
}

struct TripScreen: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var editing: Trip?; @State private var playing: Trip?; @StateObject private var photos = TripPhotos()
    var body: some View {
        if let t = app.book.trips.first(where: { $0.id == id }) {
            Page(title: t.name) {
                RoutePicture(trip: t).frame(height: 230).clipShape(RoundedRectangle(cornerRadius: 16)).accessibilityHidden(true)
                HStack { fact("\(t.days)", t.days == 1 ? "day" : "days"); fact(miles(t.km(app.book.home)).formatted(), "miles"); fact("\(t.stops.count)", t.stops.count == 1 ? "stop" : "stops") }
                Button { playing = t } label: { Label("Replay this trip", systemImage: "play.fill") }.buttonStyle(MainButton()).disabled(t.stops.isEmpty)
                if !t.note.isEmpty { Card { Text(t.note) } }
                Heading("Stops")
                VStack(spacing: 0) { ForEach(t.stops) { s in HStack { Image(systemName: "circle.fill").font(.system(size: 9)).foregroundStyle(look.accent); Text(s.name); Spacer(); if let d = s.date { Text(d.formatted(.dateTime.day().month(.abbreviated))).foregroundStyle(look.soft) } }.frame(minHeight: 44); if s.id != t.stops.last?.id { Divider().overlay(look.raised) } } }
                photoPart(t)
                HStack(spacing: 10) { Button("Edit") { editing = t }.buttonStyle(MainButton(quiet: true)); Button("Delete", role: .destructive) { app.delete(t); dismiss() }.buttonStyle(MainButton(quiet: true)) }.padding(.top, 8)
            }
            .task(id: t) { photos.load(t) }
            .sheet(item: $editing) { TripEditor(trip: $0, new: false) }
            .fullScreenCover(item: $playing) { ReplayScreen(trip: $0, photos: photos.assets) }
            .onAppear { if ["replay", "video"].contains(Trial.value("screen") ?? "") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { playing = t } } }
        }
    }
    private func fact(_ a: String, _ b: String) -> some View { VStack(spacing: 0) { Text(a).font(look.font(26, bold: true, .title2)); Text(b).font(look.font(15)).foregroundStyle(look.soft) }.frame(maxWidth: .infinity).accessibilityElement(children: .combine) }
    @ViewBuilder private func photoPart(_ t: Trip) -> some View {
        Heading("Photos")
        switch photos.state {
        case .ask: Text("See your photos from these dates and places. They stay on this phone.").foregroundStyle(look.soft); Button("Show my photos") { Task { await photos.allow(t) } }.buttonStyle(MainButton(quiet: true))
        case .denied: Text("Roamed can't see your photos. You can allow it in Settings, under Apps, Roamed.").foregroundStyle(look.soft)
        case .ready: if photos.assets.isEmpty { Text("No photos found near these stops on these dates.").foregroundStyle(look.soft) } else { LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) { ForEach(photos.assets, id: \.localIdentifier) { Thumb(asset: $0) } } }
        }
    }
}

/// The photos taken between a trip's dates and near one of its stops.
@MainActor final class TripPhotos: ObservableObject {
    enum State { case ask, denied, ready }
    @Published var state = State.ask; @Published var assets: [PHAsset] = []
    func allow(_ t: Trip) async { _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite); load(t) }
    func load(_ t: Trip) {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) { case .notDetermined: state = .ask; return; case .denied, .restricted: state = .denied; return; default: break }
        let a = Calendar.current.startOfDay(for: t.start), z = Calendar.current.startOfDay(for: t.end).addingTimeInterval(86400)
        Task {
            assets = await Task.detached { () -> [PHAsset] in
                let o = PHFetchOptions(); o.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate < %@ AND mediaType == %d", a as NSDate, z as NSDate, PHAssetMediaType.image.rawValue); o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
                var l: [PHAsset] = []; PHAsset.fetchAssets(with: o).enumerateObjects { p, _, _ in if let c = p.location?.coordinate, t.stops.contains(where: { distance($0.lat, $0.lon, c.latitude, c.longitude) < 120 }) { l.append(p) } }
                let most = 60; return l.count <= most ? l : (0..<most).map { l[$0 * l.count / most] }
            }.value; state = .ready
        }
    }
    static func picture(_ a: PHAsset, _ size: CGFloat, fill: Bool = true) async -> UIImage? {
        await withCheckedContinuation { c in let o = PHImageRequestOptions(); o.deliveryMode = .highQualityFormat; o.isNetworkAccessAllowed = true; o.resizeMode = .exact
            PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: size, height: size), contentMode: fill ? .aspectFill : .aspectFit, options: o) { i, _ in c.resume(returning: i) } }
    }
}
struct Thumb: View {
    @Environment(\.look) private var look; let asset: PHAsset; @State private var image: UIImage?
    var body: some View { look.raised.aspectRatio(1, contentMode: .fit).overlay { if let i = image { Image(uiImage: i).resizable().scaledToFill() } }.clipShape(RoundedRectangle(cornerRadius: 6)).task { image = await TripPhotos.picture(asset, 360) }.accessibilityLabel(asset.creationDate.map { "Photo, \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "Photo") }
}
/// A still of the route on the globe.
struct RoutePicture: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; let trip: Trip; @State private var image: UIImage?
    var body: some View {
        GeometryReader { g in ZStack { look.card; if let i = image { Image(uiImage: i).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height) } }
            .task(id: "\(trip.hashValueForPicture)\(look.rawValue)\(Int(g.size.width))") {
                guard let r = GlobeRenderer.shared, g.size.width > 10 else { return }; let s = Replay(trip: trip, book: app.book, look: look).poster(r, aspect: g.size.width / g.size.height); image = r.image(s, size: CGSize(width: g.size.width * 3, height: g.size.height * 3), px: 3).map { UIImage(cgImage: $0) }
            } }
    }
}
extension Trip { var hashValueForPicture: Int { var h = Hasher(); for s in stops { h.combine(s.lat); h.combine(s.lon) }; return h.finalize() } }

struct TripEditor: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; @Environment(\.dismiss) private var dismiss
    @State var trip: Trip; let new: Bool
    @State private var finding = false
    var body: some View {
        NavigationStack {
            List {
                Section { TextField("", text: $trip.name, prompt: Text("Name, like Summer in Greece").foregroundStyle(look.soft)).font(look.font(21, bold: true)); DatePicker("From", selection: $trip.start, displayedComponents: .date); DatePicker("To", selection: $trip.end, in: trip.start..., displayedComponents: .date) }.listRowBackground(look.card)
                Section {
                    ForEach($trip.stops) { $s in
                        VStack(alignment: .leading, spacing: 4) { Text(s.name).font(look.font(18, bold: true)); DatePicker("Arrived", selection: Binding { s.date ?? trip.start } set: { s.date = $0 }, displayedComponents: .date).font(look.font(15)).foregroundStyle(look.soft) }
                    }.onMove { trip.stops.move(fromOffsets: $0, toOffset: $1) }.onDelete { trip.stops.remove(atOffsets: $0) }
                    Button { finding = true } label: { Label("Add a stop", systemImage: "plus.circle.fill").font(look.font(18, bold: true)).frame(minHeight: 36) }
                } header: { Text("Stops, in order").font(look.font(15)).foregroundStyle(look.soft) } footer: { Text("Starts and ends at \(app.book.home.name). Hold a stop to move it, or swipe to delete.").font(look.font(14)).foregroundStyle(look.soft) }.listRowBackground(look.card)
                Section { TextField("", text: $trip.note, prompt: Text("Notes").foregroundStyle(look.soft), axis: .vertical).lineLimit(3...10) }.listRowBackground(look.card)
            }
            .scrollContentBackground(.hidden).background(look.bg).foregroundStyle(look.text).font(look.font(17)).tint(look.accent)
            .navigationTitle(new ? "New trip" : "Edit trip").toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { if trip.name.trimmingCharacters(in: .whitespaces).isEmpty { trip.name = trip.stops.map(\.name).prefix(2).joined(separator: " and ") }; if trip.end < trip.start { trip.end = trip.start }; app.keep(trip); app.say("\(trip.name) saved"); dismiss() }.bold().disabled(trip.stops.isEmpty) }
            }
        }
        .sheet(isPresented: $finding) { PlaceSearch(title: "Add a stop") { p in trip.stops.append(Stop(name: p.name, lat: p.lat, lon: p.lon, country: nil, date: trip.stops.last?.date ?? trip.start)) } }
    }
}
