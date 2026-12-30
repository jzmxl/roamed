import SwiftUI
import UniformTypeIdentifiers

struct Backup: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }; var data: Data
    init(_ d: Data) { data = d }; init(configuration c: ReadConfiguration) throws { data = c.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct SettingsScreen: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; @Environment(\.dismiss) private var dismiss
    @State private var home = false; @State private var saving = false; @State private var opening = false; @State private var found: Book?; @State private var wiping = false; @State private var problem: String?
    var body: some View {
        NavigationStack {
            Page(title: "Looks and settings") {
                Heading("Look")
                HStack(alignment: .top, spacing: 12) { ForEach(Look.allCases) { l in LookChoice(choice: l) } }
                Text(app.look.about).foregroundStyle(look.soft)
                Heading("Home")
                Button { home = true } label: { Card { HStack { VStack(alignment: .leading, spacing: 2) { Text(app.book.home.name).font(look.font(20, bold: true)); Text("Trips and distances start here").font(look.font(15)).foregroundStyle(look.soft) }; Spacer(); Text("Change").foregroundStyle(look.accent) } } }.buttonStyle(.plain)
                Heading("Backup")
                Text("Your map is saved on this phone only. Save a backup file before you delete the app or change phones.").foregroundStyle(look.soft)
                HStack(spacing: 10) { Button("Save a backup") { saving = true }.buttonStyle(MainButton()); Button("Open a backup") { opening = true }.buttonStyle(MainButton(quiet: true)) }
                Heading("About")
                Card { Text("Roamed counts 195 countries: the 193 members of the United Nations, plus Palestine and Vatican City. Territories and other places can be scratched off too, and are counted separately.").font(look.font(16)); Text("Maps from Natural Earth. Satellite and city light pictures from NASA. Sharper scratch pictures and place search from Apple Maps.").font(look.font(16)).foregroundStyle(look.soft); Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))").font(look.font(15)).foregroundStyle(look.soft) }
                Button("Erase my map", role: .destructive) { wiping = true }.frame(maxWidth: .infinity, minHeight: 50).foregroundStyle(look == .passport ? Look.hex(0x9E2B2B) : Look.hex(0xFF9A8A))
            }.toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .sheet(isPresented: $home) { PlaceSearch(title: "Where's home?") { p in app.book.home = Home(name: p.name, lat: p.lat, lon: p.lon) } }
        .fileExporter(isPresented: $saving, document: Backup((try? Book.coder.0.encode(app.book)) ?? Data()), contentType: .json, defaultFilename: "Roamed \(Date().formatted(.iso8601.year().month().day()))") { r in if case .success = r { app.say("Backup saved") } else if case .failure(let e) = r { problem = e.localizedDescription } }
        .fileImporter(isPresented: $opening, allowedContentTypes: [.json]) { r in
            guard case .success(let u) = r else { return }; let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
            if let d = try? Data(contentsOf: u), let b = try? Book.coder.1.decode(Book.self, from: d) { found = b } else { problem = "That file isn't a Roamed backup." }
        }
        .confirmationDialog("Open this backup?", isPresented: Binding { found != nil } set: { if !$0 { found = nil } }, titleVisibility: .visible, presenting: found) { b in
            Button("Add it to my map") { let o = app.book; app.book.merge(b); app.say("Backup added", undo: o); dismiss() }; Button("Replace my map", role: .destructive) { let o = app.book; app.book = b; app.say("Map replaced", undo: o); dismiss() }
        } message: { b in Text("It has \(b.countries.count) countries, \(b.trips.count) trips and \(b.pins.count) pins, saved on \(b.saved.formatted(date: .long, time: .omitted)).") }
        .confirmationDialog("Erase your whole map?", isPresented: $wiping, titleVisibility: .visible) { Button("Erase everything", role: .destructive) { let o = app.book; app.book = { var n = Book(); n.home = o.home; return n }(); app.say("Map erased", undo: o); dismiss() } } message: { Text("This removes every country, trip and pin.") }
        .alert("That didn't work", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }) { Button("OK") {} } message: { Text(problem ?? "") }
    }
}

/// A small live globe in each look, so you can see what you're choosing.
private struct LookChoice: View {
    @EnvironmentObject private var app: AppModel; @Environment(\.look) private var look; let choice: Look; @State private var image: UIImage?
    var body: some View {
        let on = app.look == choice
        Button { withAnimation(.easeInOut(duration: 0.25)) { app.look = choice }; UISelectionFeedbackGenerator().selectionChanged() } label: {
            VStack(spacing: 8) {
                ZStack { choice.bg; if let i = image { Image(uiImage: i).resizable().scaledToFit() } }.aspectRatio(0.86, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(on ? look.accent : look.text.opacity(0.18), lineWidth: on ? 3 : 1))
                Text(choice.name).font(choice.font(16, bold: true)).foregroundStyle(look.text).lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? look.accent : look.soft)
            }
        }.buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(choice.name).accessibilityHint(choice.about).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .task { guard image == nil, let r = GlobeRenderer.shared else { return }; var s = GlobeScene(); s.look = choice; s.states = r.states(app.book, chosen: nil); s.radius = 0.9; s.cam = Camera(lon: app.stats.latest.first.map { app.world.countries[$0.country].at[0] } ?? 8, lat: 30, zoom: 1); image = r.image(s, size: CGSize(width: 330, height: 384), px: 3).map { UIImage(cgImage: $0) } }
    }
}
