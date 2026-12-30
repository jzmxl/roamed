import SwiftUI

struct PlacesScreen: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look
    @State private var text = ""; @State private var show = 0; @State private var pin: Pin?; @State private var path: [Int] = []
    var body: some View {
        NavigationStack(path: $path) {
            Page(title: "Places") {
                HStack { Image(systemName: "magnifyingglass").foregroundStyle(look.soft); TextField("", text: $text, prompt: Text("Search countries and capitals").foregroundStyle(look.soft)).autocorrectionDisabled(); if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(look.soft).frame(width: 44, height: 44) }.accessibilityLabel("Clear") } }
                    .padding(.leading, 14).frame(minHeight: 50).background(look.card, in: RoundedRectangle(cornerRadius: 12))
                if text.isEmpty { Picker("Show", selection: $show) { Text("All").tag(0); Text("Been").tag(1); Text("Want to go").tag(2); Text("Pins").tag(3) }.pickerStyle(.segmented) }
                if show == 3 && text.isEmpty { pins } else { countries }
            }
            .navigationDestination(for: Int.self) { CountryScreen(country: $0) }
        }
        .sheet(item: $pin) { PinEditor(pin: $0) }
        .onAppear { if Trial.value("screen") == "country", path.isEmpty { path = [app.world.countryIndex["GBR"]!] }; if let s = Trial.value("show").flatMap(Int.init) { show = s } }
    }
    private var countries: some View {
        let all = app.world.search(text), l = !text.isEmpty || show == 0 ? all : show == 1 ? all.filter { app.book.countries[app.world.countries[$0].c] != nil } : all.filter { app.book.wish.contains(app.world.countries[$0].c) }
        let groups = text.isEmpty ? Dictionary(grouping: l) { app.world.countries[$0].k } : ["": l]
        return LazyVStack(alignment: .leading, spacing: 0) {
            if l.isEmpty { Text(!text.isEmpty ? "No country matches \"\(text)\"." : show == 1 ? "Nothing scratched yet. Tap a country on the map to start." : "Your bucket list is empty. Tap the bookmark on any country to add it.").foregroundStyle(look.soft).padding(.vertical, 20) }
            ForEach(groups.keys.sorted(), id: \.self) { k in
                if !k.isEmpty { Heading(k).padding(.bottom, 4) }
                ForEach(groups[k]!, id: \.self) { i in row(i); Divider().overlay(look.raised) }
            }
        }
    }
    private func row(_ i: Int) -> some View {
        let c = app.world.countries[i], m = app.book.countries[c.c], w = app.book.wish.contains(c.c)
        return NavigationLink(value: i) {
            HStack(spacing: 12) {
                Text(c.flag).font(.system(size: 26)); VStack(alignment: .leading, spacing: 1) { Text(c.n).multilineTextAlignment(.leading); if let m { Text(m.scratched ? m.year.map(String.init) ?? "Visited" : "Ready to scratch").font(look.font(14)).foregroundStyle(m.scratched ? look.soft : look.accent) } }
                Spacer(); Image(systemName: m != nil ? "checkmark.circle.fill" : w ? "bookmark.fill" : "circle").foregroundStyle(m != nil || w ? look.accent : look.soft.opacity(0.6))
            }.frame(minHeight: 54).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityValue(m != nil ? "Visited" : w ? "On your bucket list" : "Not visited")
    }
    private var pins: some View {
        VStack(spacing: 0) {
            Button { pin = Pin() } label: { Label("Add a place", systemImage: "plus") }.buttonStyle(MainButton()).padding(.bottom, 8)
            if app.book.pins.isEmpty { Text("Save restaurants, hotels and sights here. You can also press and hold anywhere on the map.").foregroundStyle(look.soft).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading) }
            ForEach(app.book.pins.reversed()) { p in PinRow(pin: p) { pin = p }; Divider().overlay(look.raised) }
        }
    }
}

struct PinRow: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; let pin: Pin, tap: () -> Void
    var body: some View {
        Button(action: tap) {
            HStack(spacing: 12) {
                Image(systemName: pin.kind.icon).foregroundStyle(look.onAccent).frame(width: 36, height: 36).background(look.accent, in: Circle())
                VStack(alignment: .leading, spacing: 1) { Text(pin.name).multilineTextAlignment(.leading); Text([pin.country.flatMap { app.world.countryIndex[$0] }.map { app.world.countries[$0].n }, pin.wish ? "Want to go" : pin.date?.formatted(.dateTime.month(.abbreviated).year())].compactMap { $0 }.joined(separator: ", ")).font(look.font(14)).foregroundStyle(look.soft) }
                Spacer(); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(look.soft)
            }.frame(minHeight: 58).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct CountryScreen: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; @Environment(\.dismiss) private var dismiss
    let country: Int
    @State private var pin: Pin?; @State private var note = ""; @State private var all = false
    var body: some View {
        let c = app.world.countries[country], m = app.book.countries[c.c], t = Target(country: country, region: nil), been = m != nil
        let pins = app.book.pins.filter { $0.country == c.c }, trips = app.book.trips.filter { $0.stops.contains { $0.country == c.c } }
        Page(title: c.n) {
            HStack(spacing: 16) {
                if let m, m.scratched { Stamp(c, m.year).frame(width: 130) } else { Text(c.flag).font(.system(size: 64)) }
                VStack(alignment: .leading, spacing: 5) {
                    if let cap = c.cap { Text("Capital: \(cap)") }; Text(c.s ? c.k : "\(c.k), territory"); Text("\(c.km.formatted(.number.precision(.significantDigits(3)))) km²"); if country != app.homeCountry { let d = distance(app.book.home.lat, app.book.home.lon, c.at[1], c.at[0]); Text("\(miles(d).formatted(.number.precision(.significantDigits(2)))) miles from \(app.book.home.name)") }
                }.font(look.font(16)).foregroundStyle(look.soft)
                Spacer(minLength: 0)
            }.padding(.vertical, 6)
            HStack(spacing: 10) {
                if m?.scratched != true { Button { go(t) } label: { Label("Scratch it off", systemImage: "hand.draw.fill") }.buttonStyle(MainButton()) } else { Button { app.show(t); dismiss() } label: { Label("See on the map", systemImage: "map.fill") }.buttonStyle(MainButton()) }
                if !been { let w = app.book.wish.contains(c.c); Button { app.toggleWish(country) } label: { Image(systemName: w ? "bookmark.fill" : "bookmark") }.buttonStyle(MainButton(quiet: true)).frame(width: 64).accessibilityLabel(w ? "Take off my bucket list" : "Add to my bucket list") }
            }
            if been {
                Card { YearPicker(year: Binding { app.book.countries[c.c]?.year } set: { app.setYear(t, $0) }); Divider().overlay(look.raised); TextField("", text: $note, prompt: Text("Notes about \(c.n)").foregroundStyle(look.soft), axis: .vertical).lineLimit(2...8).onChange(of: note) { _, n in app.book.countries[c.c]?.note = n } }
            }
            if !trips.isEmpty { Heading("Trips"); ForEach(trips) { x in NavigationLink { TripScreen(id: x.id) } label: { TripRow(trip: x) }.buttonStyle(.plain) } }
            if !pins.isEmpty { Heading("Pins"); ForEach(pins) { p in PinRow(pin: p) { pin = p } } }
            let r = app.world.regionsOfCountry[country].sorted { app.world.regions[$0].n.localizedCompare(app.world.regions[$1].n) == .orderedAscending }
            if r.count > 1 {
                let n = r.filter { app.book.regions[app.world.regions[$0].r] != nil }.count
                Meter(title: c.c == "GBR" ? "Counties and council areas" : c.c == "USA" ? "States" : "Regions", value: "\(n) of \(r.count)", share: Double(n) / Double(r.count)).padding(.top, 10)
                LazyVStack(spacing: 0) {
                    ForEach(all ? r : Array(r.prefix(12)), id: \.self) { i in let k = app.world.regions[i], on = app.book.regions[k.r] != nil, rt = Target(country: country, region: i)
                        HStack { Button { app.show(rt); dismiss() } label: { Text(k.n).frame(maxWidth: .infinity, alignment: .leading).frame(minHeight: 48).contentShape(Rectangle()) }.accessibilityHint("Shows it on the map")
                            Button { if on { app.remove(rt) } else { app.reveal(rt, year: nil) } } label: { Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? look.accent : look.soft).font(.system(size: 21)).frame(width: 48, height: 48) }.accessibilityLabel("\(k.n), \(on ? "visited" : "not visited")") }.buttonStyle(.plain)
                        Divider().overlay(look.raised) }
                }
                if r.count > 12 && !all { Button("Show all \(r.count)") { all = true }.buttonStyle(MainButton(quiet: true)) }
            }
            if been { Button("Cover \(c.n) up again", role: .destructive) { app.remove(t) }.font(look.font(16)).foregroundStyle(look == .passport ? Look.hex(0x9E2B2B) : Look.hex(0xFF9A8A)).frame(maxWidth: .infinity, minHeight: 48) }
        }
        .onAppear { note = m?.note ?? "" }.sheet(item: $pin) { PinEditor(pin: $0) }
    }
    private func go(_ t: Target) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { app.scratching = t } }
}

struct PinEditor: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; @Environment(\.dismiss) private var dismiss
    @State var pin: Pin
    @State private var finding = false; @State private var dated = false; @State private var day = Date()
    private var placed: Bool { pin.lat != 0 || pin.lon != 0 }
    var body: some View {
        let known = app.book.pins.contains { $0.id == pin.id }
        NavigationStack {
            Page(title: known ? pin.name : "Add a place") {
                Button { finding = true } label: { HStack { Image(systemName: "magnifyingglass"); Text(placed ? "Find a different place" : "Find a place"); Spacer() }.padding(.horizontal, 14).frame(minHeight: 50).background(look.card, in: RoundedRectangle(cornerRadius: 12)) }.buttonStyle(.plain)
                if placed {
                    Card {
                        TextField("", text: $pin.name, prompt: Text("Name").foregroundStyle(look.soft)).font(look.font(21, bold: true)).frame(minHeight: 40)
                        if let r = app.world.region(lat: pin.lat, lon: pin.lon) { let x = app.world.regions[r]; Text("\(app.world.countries[x.c].flag) \(x.n == app.world.countries[x.c].n ? "" : x.n + ", ")\(app.world.countries[x.c].n)").foregroundStyle(look.soft) }
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(PinKind.allCases) { k in Button { pin.kind = k } label: { Label(k.name, systemImage: k.icon).font(look.font(15, bold: pin.kind == k)).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(pin.kind == k ? look.onAccent : look.text).frame(maxWidth: .infinity, minHeight: 46).background(pin.kind == k ? look.accent : look.card, in: RoundedRectangle(cornerRadius: 12)) }.buttonStyle(.plain).accessibilityAddTraits(pin.kind == k ? .isSelected : []) }
                    }
                    Card {
                        Toggle("I want to go here", isOn: $pin.wish).tint(look.accent).frame(minHeight: 40)
                        if !pin.wish { Divider().overlay(look.raised); Toggle("Add a date", isOn: $dated).tint(look.accent).frame(minHeight: 40); if dated { DatePicker("When", selection: $day, in: ...Date(), displayedComponents: .date).tint(look.accent) } }
                        Divider().overlay(look.raised); TextField("", text: $pin.note, prompt: Text("Notes: what to order, who you went with").foregroundStyle(look.soft), axis: .vertical).lineLimit(3...10)
                    }
                    if known { Button("Delete this pin", role: .destructive) { app.delete(pin); dismiss() }.frame(maxWidth: .infinity, minHeight: 48).foregroundStyle(look == .passport ? Look.hex(0x9E2B2B) : Look.hex(0xFF9A8A)) }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { pin.date = dated && !pin.wish ? day : nil; app.keep(pin); app.say("\(pin.name) saved"); dismiss() }.bold().disabled(!placed || pin.name.trimmingCharacters(in: .whitespaces).isEmpty) }
            }
        }
        .sheet(isPresented: $finding) { PlaceSearch(title: "Find a place") { p in pin.name = p.name; pin.lat = p.lat; pin.lon = p.lon } }
        .onAppear { if let d = pin.date { dated = true; day = d }; if !placed { if Trial.value("query") == nil && Trial.on { let c = Pin(name: "Trevi Fountain", kind: .sight, lat: 41.9009, lon: 12.4833); pin = c } else { finding = true } } }
    }
}
