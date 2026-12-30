import SwiftUI

@main struct RoamedApp: App {
    @StateObject private var app = AppModel(); @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Root().environmentObject(app).environment(\.look, app.look).preferredColorScheme(app.look.dark ? .dark : .light).tint(app.look.accent)
        }.onChange(of: phase) { _, p in if p == .background { app.settle() } else if p == .active, app.tab == 0 { app.globe.wake() } }
    }
}
struct Root: View {
    @EnvironmentObject private var app: AppModel
    var body: some View {
        TabView(selection: $app.tab) {
            MapScreen().tabItem { Label("Map", systemImage: "globe.europe.africa.fill") }.tag(0)
            PlacesScreen().tabItem { Label("Places", systemImage: "list.bullet") }.tag(1)
            TripsScreen().tabItem { Label("Trips", systemImage: "airplane") }.tag(2)
            PassportScreen().tabItem { Label("Passport", systemImage: "text.book.closed.fill") }.tag(3)
        }
        .overlay(alignment: .top) { Notice().padding(.top, 8).animation(.easeOut(duration: 0.25), value: app.notice) }
        .fullScreenCover(item: $app.scratching) { ScratchScreen(target: $0) }
        .onAppear {
            switch Trial.value("screen") {
            case "places", "country": app.tab = 1; case "trips", "trip", "replay", "video", "newtrip": app.tab = 2; case "passport", "badges": app.tab = 3
            case "scratch", "scratched": app.scratching = Target(country: app.world.countryIndex[Trial.value("place") ?? "PRT"] ?? 0, region: nil); case "scratchregion": app.scratching = Target(country: app.world.countryIndex["GBR"]!, region: app.world.regionIndex["GBR.suffolk"]); default: break
            }
        }
    }
}
