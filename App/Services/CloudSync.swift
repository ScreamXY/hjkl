import Foundation

/// Keeps the seen and saved stories the same on all devices of the reader. The lists go to
/// iCloud key-value storage (`NSUbiquitousKeyValueStore`) in the reader's own iCloud account;
/// hjkl has no server. Each device merges the copy from iCloud into its own lists
/// (`SeenList.merged(with:)`, `SavedList.merged(with:)`) and writes the result back, so all
/// devices end up with the same lists even when they change them at the same time.
///
/// The store holds 1 MB in all. The seen list needs about 50 KB; the saved list goes compacted
/// and leaves out its oldest saves if it would not fit (they stay on the device that has them).
@MainActor
final class CloudSync {
    private static let savedByteLimit = 900_000

    private enum Key {
        static let seen = "seenStories"
        static let saved = "savedStories"
    }

    private let seen: SeenStore
    private let saved: SavedStore
    private var observer: (any NSObjectProtocol)?

    init(seen: SeenStore, saved: SavedStore) {
        self.seen = seen
        self.saved = saved
    }

    private var store: NSUbiquitousKeyValueStore { .default }

    /// The setting. Never in the offline UI tests, so they do not see the developer's lists.
    var isEnabled: Bool {
        #if DEBUG
        if Fixtures.isActive {
            return false
        }
        #endif
        return Preferences.iCloudSyncEnabled
    }

    /// Call once at launch.
    func start() {
        guard observer == nil else {
            return
        }
        seen.onChange = { [weak self] in self?.pushSeen() }
        saved.onChange = { [weak self] in self?.pushSaved() }
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncNow()
            }
        }
        syncNow()
    }

    /// Merges the copies in iCloud into the lists on this device and writes the result back.
    /// Runs at launch, when another device changed a list, and when the setting is turned on.
    func syncNow() {
        guard isEnabled else {
            return
        }
        store.synchronize()
        let decoder = JSONDecoder()
        if let data = store.data(forKey: Key.seen), let remote = try? decoder.decode(SeenList.self, from: data) {
            seen.merge(remote)
        }
        if let data = store.data(forKey: Key.saved), let remote = try? decoder.decode(SavedList.self, from: data) {
            saved.merge(remote)
        }
        pushSeen()
        pushSaved()
    }

    private func pushSeen() {
        write(seen.list, forKey: Key.seen)
    }

    private func pushSaved() {
        write(saved.list.compacted(byteLimit: Self.savedByteLimit), forKey: Key.saved)
    }

    private func write(_ value: some Encodable, forKey key: String) {
        let encoder = JSONEncoder()
        // The same list always gives the same bytes, so an unchanged list is not written again.
        encoder.outputFormatting = .sortedKeys
        guard isEnabled, let data = try? encoder.encode(value), store.data(forKey: key) != data else {
            return
        }
        store.set(data, forKey: key)
    }
}
