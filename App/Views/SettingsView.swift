import SwiftUI

/// Settings: the gear button in the feed header on iPhone and iPad, ⌘, on the Mac.
struct SettingsView: View {
    @AppStorage(Preferences.skipSeenStories) private var skipSeenStories = true
    @AppStorage(Preferences.showsSummaries) private var showsSummaries = true
    @AppStorage(Preferences.commentsLayout) private var commentsLayout: CommentsLayout = .pages
    @AppStorage(Preferences.syncsWithICloud) private var syncsWithICloud = true
    @State private var confirmsForget = false
    @Environment(\.dismiss) private var dismiss

    private var services: Services { .shared }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Skip stories I have seen", isOn: $skipSeenStories)
                    Button("Forget seen stories (\(services.seen.list.ids.count))", role: .destructive) {
                        confirmsForget = true
                    }
                    .disabled(services.seen.list.ids.isEmpty)
                } header: {
                    Text("Feeds")
                } footer: {
                    Text("When this is on, Top, New, Ask, Show and Jobs leave out stories you have already seen. It applies the next time a feed loads. At the end of a feed you can still show them.")
                }

                Section {
                    Toggle("Sync with iCloud", isOn: $syncsWithICloud)
                        .onChange(of: syncsWithICloud) { _, isOn in
                            if isOn {
                                services.sync.syncNow()
                            }
                        }
                } header: {
                    Text("iCloud")
                } footer: {
                    Text("Seen and saved stories stay the same on your iPhone, iPad and Mac. They are kept in your own iCloud account; hjkl has no server.")
                }

                Section {
                    Picker("Show comments as", selection: $commentsLayout) {
                        ForEach(CommentsLayout.allCases) { layout in
                            Label(layout.title, systemImage: layout.systemImage)
                                .tag(layout)
                        }
                    }
                } header: {
                    Text("Comments")
                } footer: {
                    Text("Pages: one comment per screen, up and down for threads, left and right for replies. List: the whole thread in one list.")
                }

                Section {
                    Toggle("Show TL;DR page", isOn: $showsSummaries)
                        .disabled(!services.summarizer.isAvailable)
                } header: {
                    Text("TL;DR")
                } footer: {
                    Text(services.summarizer.isAvailable
                        ? "Short summaries made on this device with Apple Intelligence. Nothing leaves your device."
                        : "Needs Apple Intelligence, which is not available or not turned on on this device.")
                }

                Section {
                    LabeledContent("Saved stories", value: "\(services.saved.list.items.count)")
                    LabeledContent("Version", value: Bundle.main.versionText)
                    Link(destination: HjklLinks.support) {
                        Label("Help and contact", systemImage: "questionmark.circle")
                    }
                    Link(destination: HjklLinks.privacyPolicy) {
                        Label("Privacy policy", systemImage: "hand.raised")
                    }
                    Link(destination: HjklLinks.contact) {
                        Label(HjklLinks.contactEmail, systemImage: "envelope")
                    }
                } header: {
                    Text("About")
                } footer: {
                    Text("Stories and comments come from the official Hacker News API and the Algolia HN Search API. hjkl is not affiliated with Y Combinator or Hacker News.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            #endif
            .confirmationDialog("Forget all seen stories?", isPresented: $confirmsForget, titleVisibility: .visible) {
                Button("Forget seen stories", role: .destructive) {
                    services.seen.forgetAll()
                }
            } message: {
                Text("Feeds will show these stories again the next time they load, also on your other devices when iCloud sync is on.")
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 520)
        #endif
    }
}

extension Bundle {
    var versionText: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(build))"
    }
}
