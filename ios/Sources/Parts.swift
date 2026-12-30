import MapKit
import SwiftUI

// Small pieces shared by every screen.

struct MainButton: ButtonStyle {
    @Environment(\.look) private var look; var quiet = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(look.font(18, bold: true)).foregroundStyle(quiet ? look.text : look.onAccent).padding(.horizontal, 18).frame(maxWidth: .infinity, minHeight: 50)
            .background(quiet ? look.raised : look.accent, in: RoundedRectangle(cornerRadius: look == .passport ? 6 : 14)).opacity(c.isPressed ? 0.75 : 1).contentShape(Rectangle())
    }
}
struct RoundButton: ButtonStyle {
    @Environment(\.look) private var look
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 18, weight: .semibold)).foregroundStyle(look.text).frame(width: 46, height: 46).background(look.card, in: Circle()).overlay(Circle().stroke(look.text.opacity(0.14))).opacity(c.isPressed ? 0.7 : 1)
    }
}
struct Card<C: View>: View {
    @Environment(\.look) private var look; @ViewBuilder var content: C
    var body: some View { VStack(alignment: .leading, spacing: 10) { content }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(look.card, in: RoundedRectangle(cornerRadius: look == .passport ? 8 : 16)) }
}
struct Meter: View {
    @Environment(\.look) private var look; let title: String, value: String, share: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text(title); Spacer(minLength: 8); Text(value).foregroundStyle(look.soft) }.font(look.font(16)).lineLimit(1).minimumScaleFactor(0.8)
            GeometryReader { g in Capsule().fill(look.raised).overlay(alignment: .leading) { Capsule().fill(look.accent).frame(width: share > 0 ? max(6, g.size.width * min(1, share)) : 0) } }.frame(height: 7)
        }.accessibilityElement(children: .ignore).accessibilityLabel("\(title), \(value)")
    }
}
/// A page in the current look, with the look's own lettering in the title.
struct Page<C: View>: View {
    @Environment(\.look) private var look; let title: String; @ViewBuilder var content: C
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 14) { content }.padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 30) }
            .background(look.bg).navigationTitle(title).toolbarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .principal) { Text(title).font(look.font(20, bold: true)).foregroundStyle(look.text).accessibilityAddTraits(.isHeader) } }
            .foregroundStyle(look.text).font(look.font(17)).lineSpacing(look == .gold ? 4 : 1)
    }
}
struct Heading: View { @Environment(\.look) private var look; let text: String; init(_ t: String) { text = t }; var body: some View { Text(text).font(look.font(20, bold: true, .title3)).foregroundStyle(look.text).padding(.top, 8).accessibilityAddTraits(.isHeader) } }

struct Notice: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look
    var body: some View {
        if let n = app.notice {
            HStack(spacing: 14) { Text(n).font(look.font(16)); if app.canUndo { Button("Undo") { app.undo() }.font(look.font(16, bold: true)).foregroundStyle(look.accent).frame(minHeight: 44) } }
                .foregroundStyle(look.text).padding(.horizontal, 18).padding(.vertical, app.canUndo ? 2 : 12).background(look.raised, in: RoundedRectangle(cornerRadius: 14)).padding(.horizontal, 20).transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// A rubber stamp for a country, a little crooked, as they always are.
struct Stamp: View {
    @Environment(\.look) private var look; let country: Country, year: Int?, big: Bool
    init(_ c: Country, _ y: Int?, big: Bool = false) { country = c; year = y; self.big = big }
    private var tone: Color { look == .passport ? Look.inks[country.ink % 6] : look == .gold ? [look.accent, look.second, Look.hex(0xE58B6B)][country.ink % 3] : [look.accent, look.second, Look.hex(0xB9A6FF)][country.ink % 3] }
    private var turn: Double { Double((country.c.unicodeScalars.reduce(0) { $0 &* 31 &+ Int($1.value) }) % 9) - 4 }
    var body: some View {
        let k: CGFloat = big ? 1.5 : 1
        VStack(spacing: 2 * k) {
            Text(country.c).font(look.font(11 * k, bold: true)).tracking(3 * k)
            Text(country.n).font(look.font(17 * k, bold: true)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
            Text(year.map(String.init) ?? "Visited").font(look.font(13 * k))
        }
        .foregroundStyle(tone).padding(.horizontal, 12 * k).padding(.vertical, 9 * k).frame(minWidth: 92 * k, maxWidth: big ? 260 : .infinity, minHeight: 76 * k)
        .background { shape(k) }.rotationEffect(.degrees(turn)).accessibilityElement(children: .ignore).accessibilityLabel("\(country.n), \(year.map(String.init) ?? "visited")")
    }
    @ViewBuilder private func shape(_ k: CGFloat) -> some View {
        switch country.ink % 3 {
        case 0: RoundedRectangle(cornerRadius: 6 * k).stroke(tone, lineWidth: 2 * k).padding(1).overlay(RoundedRectangle(cornerRadius: 4 * k).stroke(tone, lineWidth: 0.8 * k).padding(4 * k))
        case 1: Capsule().stroke(tone, lineWidth: 2 * k).padding(1)
        default: Rectangle().stroke(tone, style: StrokeStyle(lineWidth: 2 * k, dash: [7 * k, 2.5 * k])).padding(1)
        }
    }
}

struct YearPicker: View {
    @Environment(\.look) private var look; @Binding var year: Int?; var title = "When were you there?"
    var body: some View {
        HStack { Text(title); Spacer()
            Picker(title, selection: $year) { Text("Not sure").tag(Int?.none); ForEach((1940...Calendar.current.component(.year, from: Date())).reversed(), id: \.self) { Text(String($0)).tag(Int?.some($0)) } }.pickerStyle(.menu).tint(look.accent).labelsHidden()
        }.font(look.font(17)).foregroundStyle(look.text).frame(minHeight: 44)
    }
}

struct Place: Identifiable, Hashable { let id = UUID(); var name: String, detail: String, lat: Double, lon: Double }

/// Finds a town, hotel or restaurant. Bigger towns come from the app itself, so they work offline.
struct PlaceSearch: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; @Environment(\.dismiss) private var dismiss
    let title: String, pick: (Place) -> Void
    @State private var text = ""; @State private var online: [Place] = []; @State private var looking = false; @State private var failed = false; @State private var locator = Locator()
    @FocusState private var typing: Bool
    private var towns: [Place] {
        let q = plain(text); guard q.count > 1 else { return [] }
        return app.world.cities.lazy.filter { plain($0.name).hasPrefix(q) }.prefix(5).map { Place(name: $0.name, detail: app.world.countries[$0.country].n, lat: $0.lat, lon: $0.lon) }
    }
    var body: some View {
        NavigationStack {
            Page(title: title) {
                HStack { Image(systemName: "magnifyingglass").foregroundStyle(look.soft); TextField("", text: $text, prompt: Text("City, hotel, restaurant or address").foregroundStyle(look.soft)).focused($typing).submitLabel(.search).autocorrectionDisabled(); if looking { ProgressView().tint(look.accent) } }
                    .padding(.horizontal, 14).frame(minHeight: 50).background(look.card, in: RoundedRectangle(cornerRadius: 12))
                if text.isEmpty { Button { Task { if let l = await locator.here() { let c = app.world.city(lat: l.lat, lon: l.lon)?.name ?? "Here"; done(Place(name: c, detail: "", lat: l.lat, lon: l.lon)) } else { app.say("Roamed can't see your location. You can allow it in Settings.") } } } label: { row("Where I am now", "", "location.fill") } }
                let t = towns
                ForEach(t) { p in Button { done(p) } label: { row(p.name, p.detail, "building.2") } }
                ForEach(online) { p in Button { done(p) } label: { row(p.name, p.detail, "mappin.circle") } }
                if failed && t.isEmpty { Text("No matches. Check the spelling, or your connection if you're looking for somewhere small.").foregroundStyle(look.soft) }
            }.buttonStyle(.plain).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .onAppear { typing = true; if let q = Trial.value("query") { text = q } }
        .task(id: text) {
            failed = false; guard text.count > 2 else { online = []; return }
            try? await Task.sleep(for: .milliseconds(350)); if Task.isCancelled { return }
            looking = true; defer { looking = false }; let r = MKLocalSearch.Request(); r.naturalLanguageQuery = text; r.region = MKCoordinateRegion(.world)
            let found = try? await MKLocalSearch(request: r).start(); if Task.isCancelled { return }
            online = (found?.mapItems ?? []).prefix(12).map { Place(name: $0.name ?? text, detail: [$0.placemark.locality, $0.placemark.country].compactMap { $0 }.joined(separator: ", "), lat: $0.placemark.coordinate.latitude, lon: $0.placemark.coordinate.longitude) }
            failed = online.isEmpty
        }
    }
    private func done(_ p: Place) { pick(p); dismiss() }
    private func row(_ n: String, _ d: String, _ icon: String) -> some View {
        HStack(spacing: 14) { Image(systemName: icon).foregroundStyle(look.accent).frame(width: 26); VStack(alignment: .leading, spacing: 1) { Text(n); if !d.isEmpty { Text(d).font(look.font(14)).foregroundStyle(look.soft) } }; Spacer() }.frame(minHeight: 50).contentShape(Rectangle())
    }
}

final class Locator: NSObject, CLLocationManagerDelegate {
    private let m = CLLocationManager(); private var waiting: CheckedContinuation<Spot?, Never>?
    @MainActor func here() async -> Spot? {
        waiting?.resume(returning: nil); waiting = nil; m.delegate = self
        return await withCheckedContinuation { c in waiting = c; if m.authorizationStatus == .notDetermined { m.requestWhenInUseAuthorization() } else { ask() } }
    }
    private func ask() { switch m.authorizationStatus { case .authorizedAlways, .authorizedWhenInUse: m.requestLocation(); case .notDetermined: break; default: end(nil) } }
    private func end(_ s: Spot?) { waiting?.resume(returning: s); waiting = nil }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { if waiting != nil { ask() } }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) { end(l.last.map { Spot(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }) }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { end(nil) }
}
struct Shared: UIViewControllerRepresentable {
    let items: [Any]; func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }; func updateUIViewController(_ v: UIActivityViewController, context: Context) {}
}
struct Gift: Identifiable { let id = UUID(); let url: URL }
