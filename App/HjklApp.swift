import SwiftUI

@main
struct HjklApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Cover images and article images come from many sites; keep them around while scrolling.
        URLCache.shared = URLCache(memoryCapacity: 64 * 1_024 * 1_024, diskCapacity: 256 * 1_024 * 1_024)
        #if DEBUG
        Fixtures.installIfRequested()
        #endif
        Preferences.register()
        Services.shared.sync.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(.hnOrange)
        }
        #if os(macOS)
        .defaultSize(width: 1_100, height: 820)
        #endif
        // The whole app, not one window: what waits to go to iCloud goes before it is suspended.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                Services.shared.sync.flush()
            }
        }

        #if os(macOS)
        Settings {
            SettingsView()
        }
        #endif
    }
}

struct RootView: View {
    @SceneStorage("selectedFeed") private var selection: Feed = .top
    @State private var models = Dictionary(uniqueKeysWithValues: Feed.allCases.map { ($0, FeedModel(feed: $0)) })
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $selection) {
            // iPhone shows the first four as tabs and the rest under "More".
            ForEach(Feed.allCases) { feed in
                Tab(feed.title, systemImage: feed.systemImage, value: feed) {
                    if let model = models[feed] {
                        FeedScreen(model: model)
                    }
                }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        #if os(iOS)
        .tabBarMinimizeBehavior(.onScrollDown)
        #endif
        // Back after a break: the feed on screen catches up with the ranking of now. Other
        // feeds do it when their tab appears.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, let model = models[selection] {
                Task { await model.freshenIfStale() }
            }
        }
        #if DEBUG
        .onAppear {
            if let feed = DebugLaunch.feed {
                selection = feed
            }
        }
        #endif
    }
}
