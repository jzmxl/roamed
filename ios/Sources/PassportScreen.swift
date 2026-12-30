import SwiftUI

struct PassportScreen: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look
    private struct Group: Identifiable { let id: Int, l: [(country: Int, year: Int?)] }
    var body: some View {
        let s = app.stats, groups = Dictionary(grouping: s.latest) { $0.year ?? 0 }.map { Group(id: $0.key, l: $0.value) }.sorted { $0.id > $1.id }
        NavigationStack {
            ScrollViewReader { r in
                Page(title: "Passport") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        tile("\(s.countries)", s.territories > 0 ? "countries, plus \(s.territories) \(s.territories == 1 ? "territory" : "territories")" : s.countries == 1 ? "country" : "countries"); tile("\(Int(s.percent.rounded()))%", "of the world")
                        tile("\(s.regions)", s.regions == 1 ? "region" : "regions"); tile(miles(s.tripKm).formatted(), "miles on trips")
                    }
                    if let f = s.furthest { Card { Text("Furthest from home").font(look.font(15)).foregroundStyle(look.soft); Text("\(app.world.countries[f.country].flag)  \(app.world.countries[f.country].n), \(miles(f.km).formatted(.number.precision(.significantDigits(2)))) miles").font(look.font(20, bold: true)) } }
                    Heading("Continents"); Card { VStack(spacing: 16) { ForEach(s.continents, id: \.name) { c in Meter(title: c.name, value: "\(c.have) of \(c.total)", share: Double(c.have) / Double(c.total)) } }.padding(.vertical, 4) }
                    Heading("Stamps")
                    if groups.isEmpty { Text("Scratch off a country to get its stamp.").foregroundStyle(look.soft) }
                    ForEach(groups) { g in
                        Text(g.id == 0 ? "Date not set" : String(g.id)).font(look.font(17, bold: true)).foregroundStyle(look.soft).padding(.top, 4)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 16) { ForEach(g.l, id: \.country) { x in NavigationLink(value: x.country) { Stamp(app.world.countries[x.country], x.year) }.buttonStyle(.plain) } }
                    }
                    Heading("Badges").id("badges")
                    VStack(spacing: 0) { ForEach(s.badges.sorted { ($0.done ? 0 : 1) < ($1.done ? 0 : 1) }) { b in badge(b); Divider().overlay(look.raised) } }
                }.navigationDestination(for: Int.self) { CountryScreen(country: $0) }
                .onAppear { if Trial.value("screen") == "badges" { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { r.scrollTo("badges", anchor: .top) } } }
            }
        }
    }
    private func tile(_ a: String, _ b: String) -> some View { VStack(alignment: .leading, spacing: 2) { Text(a).font(look.font(32, bold: true, .title)).lineLimit(1).minimumScaleFactor(0.6); Text(b).font(look.font(15)).foregroundStyle(look.soft).lineLimit(2, reservesSpace: true) }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(look.card, in: RoundedRectangle(cornerRadius: look == .passport ? 8 : 16)).accessibilityElement(children: .combine) }
    private func badge(_ b: Badge) -> some View {
        HStack(spacing: 14) {
            Image(systemName: b.icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(b.done ? look.onAccent : look.soft).frame(width: 46, height: 46).background(b.done ? look.accent : look.raised, in: Circle())
            VStack(alignment: .leading, spacing: 1) { Text(b.name).font(look.font(18, bold: true)); Text(b.detail).font(look.font(15)).foregroundStyle(look.soft) }
            Spacer(); if b.done { Image(systemName: "checkmark").foregroundStyle(look.accent).accessibilityLabel("Earned") } else { Text("\(b.have.formatted()) of \(b.need.formatted())").font(look.font(15)).foregroundStyle(look.soft) }
        }.padding(.vertical, 9).accessibilityElement(children: .combine)
    }
}
