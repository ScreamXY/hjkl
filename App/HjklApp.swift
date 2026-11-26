import SwiftUI

@main
struct HjklApp: App {
    init() {
        // Cover images and article images come from many sites; keep them around while scrolling.
        URLCache.shared = URLCache(memoryCapacity: 64 * 1_024 * 1_024, diskCapacity: 256 * 1_024 * 1_024)
        #if DEBUG
        Fixtures.installIfRequested()
        #endif
        Preferences.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(.hnOrange)
        }
        #if os(macOS)
        .defaultSize(width: 1_100, height: 820)
        #endif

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
        #if DEBUG
        .onAppear {
            if let feed = DebugLaunch.feed {
                selection = feed
            }
        }
        #endif
    }
}
