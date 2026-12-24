import SwiftUI
import WebKit

/// The original website in an in-app web view (WebKit for SwiftUI).
struct WebSheet: View {
    let url: URL
    @State private var page = WebPage()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            WebView(page)
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    if page.isLoading {
                        ProgressView(value: page.estimatedProgress)
                            .progressViewStyle(.linear)
                            .tint(Color.hnOrange)
                    }
                }
                .navigationTitle(page.title.isEmpty ? (url.host() ?? "") : page.title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") {
                            dismiss()
                        }
                        .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                        ShareLink(item: page.url ?? url)
                        Link(destination: page.url ?? url) {
                            Label("Open in browser", systemImage: "safari")
                        }
                    }
                }
        }
        .task {
            do {
                for try await _ in page.load(URLRequest(url: url)) {}
            } catch {
                // The web view shows its own error page.
            }
        }
        #if os(macOS)
        .frame(minWidth: 800, idealWidth: 1_000, minHeight: 640, idealHeight: 820)
        #endif
    }
}

extension View {
    /// Web links inside this view (articles, comments) open in the web sheet; mail and other
    /// links go to the system. The override sits below the sheet, so the sheet itself keeps
    /// the system's `openURL` and its "Open in browser" leaves the app. Apply it before other
    /// presentations: content presented above an `openURL` override inherits it.
    func webSheet(_ page: Binding<IdentifiedURL?>) -> some View {
        environment(\.openURL, OpenURLAction { url in
            guard url.isWebLink else {
                return .systemAction
            }
            page.wrappedValue = IdentifiedURL(url: url)
            return .handled
        })
        .sheet(item: page) { page in
            WebSheet(url: page.url)
        }
    }
}

/// All keyboard shortcuts. Opened with "?" or the keyboard button on iPad and Mac.
struct ShortcutsSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let groups: [(String, [(String, String)])] = [
        ("Stories", [
            ("↓  PgDn  Space  j", "Next story"),
            ("↑  PgUp  ⇧Space  k", "Previous story"),
            ("g g  /  G", "First / last story"),
        ]),
        ("Pages", [
            ("→  l", "Next page"),
            ("←  h", "Previous page"),
            ("Home  0  /  End  $", "First / last page"),
        ]),
        ("Actions", [
            ("c", "Comments"),
            ("s", "Save or unsave the story"),
            ("o", "Open website"),
            ("r", "Refresh"),
            ("?", "These shortcuts"),
            ("Esc", "Close"),
        ]),
        ("In comments", [
            ("↓ ↑  j k", "Next / previous thread"),
            ("→ ←  l h", "Next / previous reply"),
            ("t", "Switch between pages and list"),
            ("n", "Next thread (in the list)"),
            ("o", "Open on Hacker News"),
        ]),
    ]

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.0) { group in
                    Section(group.0) {
                        ForEach(group.1, id: \.0) { keys, action in
                            LabeledContent(action) {
                                Text(keys)
                                    .font(.body.monospaced())
                            }
                        }
                    }
                }
            }
            .navigationTitle("Keyboard")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        // "Done" has Return, and a button takes only one shortcut.
        .background {
            Button("Close") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .focusable(false)
            .opacity(0)
            .accessibilityHidden(true)
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 480)
        #endif
    }
}
