import Foundation

/// Keeps the seen and saved stories the same on all devices of the reader. The lists go to
/// iCloud key-value storage (`NSUbiquitousKeyValueStore`) in the reader's own iCloud account;
/// hjkl has no server. Each device merges the copy from iCloud into its own lists
/// (`SeenList.merged(with:)`, `SavedList.merged(with:)`) and writes the result back, so all
/// devices end up with the same lists even when they change them at the same time.
///
/// The store holds 1 MB in all. The seen list needs about 100 KB (ids with the time they were
/// seen); the saved list goes compacted and leaves out its oldest saves if it would not fit (they
/// stay on the device that has them).
@MainActor
final class CloudSync {
    private static let savedByteLimit = 850_000
    /// The seen list changes with every swipe. Its changes go to iCloud together, this long
    /// after the last one, or when the app leaves the foreground.
    private static let seenPushDelay: Duration = .seconds(5)

    private enum Key {
        static let seen = "seenStories"
        static let saved = "savedStories"
    }

    private let seen: SeenStore
    private let saved: SavedStore
    private var observer: (any NSObjectProtocol)?
    private var pendingSeenPush: Task<Void, Never>?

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
        seen.onChange = { [weak self] in self?.schedulePushSeen() }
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
        // A list nobody has changed yet is not written. On a new device the copy in iCloud may
        // not be downloaded yet, and the empty list would take its place there.
        if seen.list != SeenList() {
            pushSeen()
        }
        if saved.list != SavedList() {
            pushSaved()
        }
    }

    /// Writes the changes that are still waiting. Call when the app leaves the foreground.
    func flush() {
        if pendingSeenPush != nil {
            pushSeen()
        }
    }

    private func schedulePushSeen() {
        pendingSeenPush?.cancel()
        pendingSeenPush = Task { [weak self] in
            try? await Task.sleep(for: Self.seenPushDelay)
            if !Task.isCancelled {
                self?.pushSeen()
            }
        }
    }

    private func pushSeen() {
        pendingSeenPush?.cancel()
        pendingSeenPush = nil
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
