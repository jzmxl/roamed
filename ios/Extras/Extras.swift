import SwiftUI
import WidgetKit

struct Moment: TimelineEntry { let date: Date, data: GlanceData? }
struct Source: TimelineProvider {
    func placeholder(in: Context) -> Moment { Moment(date: Date(), data: nil) }
    func getSnapshot(in: Context, completion: @escaping (Moment) -> Void) { completion(Moment(date: Date(), data: .read())) }
    func getTimeline(in: Context, completion: @escaping (Timeline<Moment>) -> Void) { completion(Timeline(entries: [Moment(date: Date(), data: .read())], policy: .never)) }
}
struct GlanceView: View {
    @Environment(\.widgetFamily) private var family; let data: GlanceData?
    var body: some View {
        let l = data?.look ?? .gold, n = data?.countries ?? 0
        switch family {
        case .accessoryCircular: Gauge(value: Double(data?.percent ?? 0), in: 0...100) { Image(systemName: "globe") } currentValueLabel: { Text("\(n)") }.gaugeStyle(.accessoryCircular)
        case .accessoryRectangular: VStack(alignment: .leading) { Text("\(n) countries").font(.headline); Text("\(data?.percent ?? 0)% of the world"); if let x = data?.latest, !x.isEmpty { Text("Latest: \(x)") } }.frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium: HStack(spacing: 14) { globe; words(l, n).frame(maxWidth: .infinity, alignment: .leading) }.padding(14)
        default: ZStack(alignment: .bottomLeading) { globe.padding(.bottom, 34).frame(maxWidth: .infinity); VStack(alignment: .leading, spacing: 0) { Text("\(n) countries").font(l.font(19, bold: true)); Text("\(data?.percent ?? 0)% of the world").font(l.font(14)).foregroundStyle(l.soft) }.lineLimit(1).minimumScaleFactor(0.7) }.foregroundStyle(l.text).padding(12)
        }
    }
    @ViewBuilder private var globe: some View { if let p = data?.picture, let i = UIImage(data: p) { Image(uiImage: i).resizable().scaledToFit().clipShape(Circle()).accessibilityHidden(true) } else { Image(systemName: "globe.europe.africa.fill").resizable().scaledToFit().foregroundStyle((data?.look ?? .gold).accent) } }
    private func words(_ l: Look, _ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(n) \(n == 1 ? "country" : "countries")").font(l.font(24, bold: true)); Text("\(data?.percent ?? 0)% of the world").font(l.font(16)).foregroundStyle(l.soft)
            if let d = data { if d.ready > 0 { Text("\(d.ready) ready to scratch").font(l.font(16, bold: true)).foregroundStyle(l.accent) } else if !d.latest.isEmpty { Text("Latest: \(d.latest)").font(l.font(16)).foregroundStyle(l.accent) } } else { Text("Open Roamed to start").font(l.font(16)).foregroundStyle(l.accent) }
        }.foregroundStyle(l.text).lineLimit(1).minimumScaleFactor(0.7)
    }
}
@main struct Extras: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "roamed", provider: Source()) { e in GlanceView(data: e.data).containerBackground(for: .widget) { (e.data?.look ?? .gold).bg } }
            .configurationDisplayName("My map").description("Your globe and how much of the world you've seen.").supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular]).contentMarginsDisabled()
    }
}
