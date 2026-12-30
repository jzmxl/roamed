import SwiftUI

struct MapScreen: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look
    @State private var adding = false; @State private var settings = false; @State private var pin: Pin?; @State private var poster: Gift?; @State private var scanning = false; @State private var first = true
    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                if GlobeRenderer.shared == nil { Text("This device can't draw the map.").foregroundStyle(look.soft) }
                GlobeView(control: app.globe, look: look, regions: app.regions, flat: app.flat, states: app.states, hops: app.hops, drops: app.drops, label: "Map. \(app.stats.countries) countries visited. Use the Places tab to browse them as a list.")
                controls
            }.clipped()
            panel.frame(maxWidth: .infinity, minHeight: 208, alignment: .top).padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 10)
                .background(app.chosen == nil ? look.bg : look.card, in: UnevenRoundedRectangle(topLeadingRadius: app.chosen == nil ? 0 : 22, topTrailingRadius: app.chosen == nil ? 0 : 22))
        }
        .background(look.bg).foregroundStyle(look.text).font(look.font(17))
        .animation(.easeOut(duration: 0.2), value: app.chosen)
        .sheet(isPresented: $adding) { PinEditor(pin: Pin()) }
        .sheet(item: $pin) { PinEditor(pin: $0) }
        .sheet(isPresented: $settings) { SettingsScreen() }
        .sheet(isPresented: $scanning) { PhotoScan() }
        .sheet(item: $poster) { Shared(items: [$0.url]) }
        .onAppear {
            app.globe.wake(); app.globe.onTap = tapped; app.globe.onHold = { s, _ in held(s) }; guard first else { return }; first = false
            if let c = app.stats.latest.first { let a = app.world.countries[c.country].at; app.globe.fly(to: Camera(lon: a[0], lat: max(-30, min(40, a[1] - 8)), zoom: 1), time: Trial.on ? 0 : 1.6) }
            switch Trial.value("screen") {
            case "settings": settings = true; case "pin": adding = true; case "photos": scanning = true; case "flat": app.flat = true; app.globe.fly(to: Camera(lon: 10, lat: 25, zoom: 0.36), time: 0)
            case "uk": app.regions = true; app.globe.look(at: [-8, 50, 2, 58.5], time: 0); case "card": if let i = app.world.countryIndex["PRT"] { app.show(Target(country: i, region: nil)) }
            case "tap": app.globe.fly(to: Camera(lon: 9, lat: 44, zoom: 4), time: 0); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if let p = app.globe.point(Spot(lat: 48.9, lon: 9.2)), let s = app.globe.spot(p) { tapped(s, p) } }
            case "europe": app.globe.fly(to: Camera(lon: 12, lat: 46, zoom: 3.2), time: 0); default: break
            }
        }
        .onDisappear { app.globe.sleep() }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(app.stats.countries) \(app.stats.countries == 1 ? "country" : "countries")").font(look.font(30, bold: true, .title)).lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 12)
            Text(app.regions ? "\(app.stats.regions) regions" : "\(Int(app.stats.percent.rounded()))% of the world").font(look.font(17)).foregroundStyle(look.soft).lineLimit(1).minimumScaleFactor(0.7)
        }.padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 8).background(look.bg)
    }
    private var controls: some View {
        VStack {
            HStack(alignment: .top) {
                Button { app.regions.toggle(); if app.regions, app.chosen == nil { app.globe.look(at: app.homeCountry.map { app.world.countries[$0].b } ?? [-8, 50, 2, 58.5], most: 14) } } label: { Label(app.regions ? "Regions" : "Countries", systemImage: app.regions ? "square.grid.3x3.fill" : "globe") .font(look.font(16, bold: true)).padding(.horizontal, 14).frame(minHeight: 46).background(look.card, in: Capsule()).overlay(Capsule().stroke(look.text.opacity(0.14))) }
                    .buttonStyle(.plain).accessibilityLabel("Showing \(app.regions ? "regions" : "countries")").accessibilityHint("Switches between countries and regions")
                Spacer()
                VStack(spacing: 10) {
                    Button { settings = true } label: { Image(systemName: "paintpalette.fill") }.accessibilityLabel("Looks and settings")
                    Button { app.flat.toggle(); app.globe.zoomOut() } label: { Image(systemName: app.flat ? "globe" : "map.fill") }.accessibilityLabel(app.flat ? "Show the globe" : "Show a flat map")
                    Button { share() } label: { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("Share a picture of my map")
                }.buttonStyle(RoundButton())
            }
            Spacer()
            HStack(alignment: .bottom) {
                if !app.stats.ready.isEmpty && app.chosen == nil { Button { let i = app.stats.ready[0]; app.show(Target(country: i, region: nil)) } label: { Label("\(app.stats.ready.count) ready to scratch", systemImage: "sparkles").font(look.font(16, bold: true)).foregroundStyle(look.onAccent).padding(.horizontal, 14).frame(minHeight: 46).background(look.accent, in: Capsule()) }.buttonStyle(.plain) }
                Spacer()
                VStack(spacing: 10) {
                    Button { app.chosen = nil; app.globe.zoomOut() } label: { Image(systemName: "arrow.down.right.and.arrow.up.left") }.accessibilityLabel("Zoom right out")
                    Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add a place")
                }.buttonStyle(RoundButton())
            }
        }.padding(14)
    }

    // The part under the map belongs to the look: goals on foil, stamps in the passport, distances at night.
    @ViewBuilder private var panel: some View {
        if let c = app.chosen { PlaceCard(target: c) }
        else if app.book.countries.isEmpty { welcome }
        else { switch look { case .gold: goals; case .passport: stamps; case .night: flights } }
    }
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tap any country you've been to and scratch it off, or let your photos fill the map in.").fixedSize(horizontal: false, vertical: true)
            Button("Find my trips in Photos") { scanning = true }.buttonStyle(MainButton())
            Text("Your photos are only read on this phone.").font(look.font(14)).foregroundStyle(look.soft)
        }
    }
    private var goals: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let n = app.stats.next { Meter(title: "Next badge: \(n.need) \(n.need == 1 ? "country" : "countries")", value: "\(n.need - n.have) to go", share: Double(n.have) / Double(n.need)) }
            Meter(title: "World so far", value: "\(app.stats.countries) of 195", share: app.stats.percent / 100)
            if let l = app.stats.newest { HStack { Text("Latest scratch"); Spacer(); Text("\(app.world.countries[l.country].n) \(l.year.map(String.init) ?? "")").font(look.font(17, bold: true)).foregroundStyle(look.accent) } }
        }.padding(.top, 4)
    }
    private var stamps: some View {
        let l = Array(app.stats.latest.prefix(6))
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) { ForEach(l, id: \.country) { x in Button { app.show(Target(country: x.country, region: nil)) } label: { Stamp(app.world.countries[x.country], x.year) }.buttonStyle(.plain) } }
    }
    private var flights: some View {
        let here = app.homeCountry, l = app.stats.latest.filter { $0.country != here }.prefix(3)
        return VStack(spacing: 0) {
            HStack { Text("Return miles from \(app.book.home.name)").foregroundStyle(look.second); Spacer(); Text(miles(app.stats.returnKm), format: .number).contentTransition(.numericText()) }.font(look.font(17, bold: true)).padding(.bottom, 10)
            ForEach(l, id: \.country) { x in let a = app.world.countries[x.country]
                Divider().overlay(look.raised); HStack { Text("\(a.flag)  \(a.n) \(x.year.map(String.init) ?? "")"); Spacer(); Text("\(miles(distance(app.book.home.lat, app.book.home.lon, a.at[1], a.at[0]) * 2).formatted()) miles").foregroundStyle(look.soft) }.frame(minHeight: 46) }
        }
    }

    private func tapped(_ s: Spot, _ p: CGPoint) {
        let near = app.book.pins.compactMap { x -> (Pin, Double)? in app.globe.point(Spot(lat: x.lat, lon: x.lon)).map { (x, hypot($0.x - p.x, $0.y - p.y)) } }.filter { $0.1 < 20 }.min { $0.1 < $1.1 }
        if let n = near, app.globe.reach < 1.5 { pin = n.0; return }
        guard let r = app.world.region(lat: s.lat, lon: s.lon, reach: app.globe.reach) else { app.chosen = nil; return }
        let t = Target(country: app.world.regions[r].c, region: app.regions ? r : nil, at: s); app.chosen = t == app.chosen ? nil : t
        UISelectionFeedbackGenerator().selectionChanged()
    }
    private func held(_ s: Spot) { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); pin = Pin(name: app.world.city(lat: s.lat, lon: s.lon, within: 25)?.name ?? "", lat: s.lat, lon: s.lon) }
    private func share() { if let u = Poster.make(app) { poster = Gift(url: u) } else { app.say("Couldn't make the picture. Try again.") } }
}

struct PlaceCard: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; let target: Target
    @State private var more = false
    var body: some View {
        let c = app.world.countries[target.country], m = app.mark(target), open = m?.scratched ?? false
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(target.region == nil ? "\(c.flag)  \(c.n)" : app.name(target)).font(look.font(24, bold: true, .title2)).lineLimit(2).minimumScaleFactor(0.7)
                    Text(line(c)).font(look.font(16)).foregroundStyle(look.soft)
                }
                Spacer(minLength: 6); Button { app.chosen = nil } label: { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(look.soft).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Close").padding(.top, -8).padding(.trailing, -10)
            }
            if open {
                HStack(spacing: 10) {
                    Button("Open") { more = true }.buttonStyle(MainButton())
                    Button("Cover up") { app.remove(target); app.chosen = nil }.buttonStyle(MainButton(quiet: true))
                }
            } else {
                HStack(spacing: 10) {
                    Button { app.scratching = target } label: { Label("Scratch it off", systemImage: "hand.draw.fill") }.buttonStyle(MainButton())
                    if target.region == nil && m == nil { let w = app.book.wish.contains(c.c); Button { app.toggleWish(target.country) } label: { Image(systemName: w ? "bookmark.fill" : "bookmark") }.buttonStyle(MainButton(quiet: true)).frame(width: 64).accessibilityLabel(w ? "Take off my bucket list" : "Add to my bucket list") }
                }
                Button(m == nil ? "About \(target.region == nil ? c.n : app.name(target))" : "Details") { more = true }.font(look.font(16, bold: true)).foregroundStyle(look.accent).frame(maxWidth: .infinity, minHeight: 40)
            }
        }
        .sheet(isPresented: $more) { NavigationStack { CountryScreen(country: target.country).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { more = false } } } }.environment(\.look, look) }
    }
    private func line(_ c: Country) -> String {
        if target.region != nil { let n = app.world.regionsOfCountry[target.country]; return "\(c.flag) \(c.n), \(n.filter { app.book.regions[app.world.regions[$0].r] != nil }.count) of \(n.count) regions" }
        if let m = app.mark(target) { return m.scratched ? (m.year.map { "Visited in \($0)" } ?? "Visited") : "You've been here. Ready to scratch." }
        return [c.cap.map { "Capital: \($0)" }, c.s ? c.k : "\(c.k), territory"].compactMap { $0 }.joined(separator: ", ")
    }
}

/// A picture of the whole map to share.
@MainActor enum Poster {
    static func make(_ app: AppModel) -> URL? {
        guard let g = GlobeRenderer.shared else { return nil }
        let look = app.look, size = CGSize(width: 1080, height: 1350); var s = GlobeScene(); s.look = look; s.states = g.states(app.book, chosen: nil); s.regions = app.regions; s.hops = app.hops; s.cam = app.globe.scene.cam; s.flat = app.flat ? 1 : 0; s.radius = 0.9
        if app.flat && s.cam.zoom < 0.5 { s.cam.zoom = 0.35 } else if s.cam.zoom < 1.4 { s.cam.zoom = 1 }
        guard let map = g.image(s, size: size, px: 3) else { return nil }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        let i = UIGraphicsImageRenderer(size: size, format: f).image { c in
            UIImage(cgImage: map).draw(in: CGRect(origin: .zero, size: size)); let t = UIColor(look.text), so = UIColor(look.soft)
            func put(_ s: String, _ z: CGFloat, _ col: UIColor, _ y: CGFloat) { let a = NSAttributedString(string: s, attributes: [.font: look.uiFont(z), .foregroundColor: col]), w = a.size().width; a.draw(at: CGPoint(x: 540 - w / 2, y: y)) }
            put("\(app.stats.countries) \(app.stats.countries == 1 ? "country" : "countries")", 92, t, 40); put("\(Int(app.stats.percent.rounded()))% of the world so far", 40, so, 1230); put("Roamed", 30, UIColor(look.accent), 1286)
        }
        let u = URL.temporaryDirectory.appendingPathComponent("My map.png"); do { try i.pngData()?.write(to: u); return u } catch { return nil }
    }
}
