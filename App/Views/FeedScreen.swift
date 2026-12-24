import SwiftUI

/// Callbacks a story page needs from its feed screen.
struct StoryActions {
    var openComments: (Story) -> Void
    var openWeb: (URL) -> Void
}

struct IdentifiedURL: Identifiable {
    let url: URL
    var id: URL { url }
}

/// A feed as a vertical pager: one story per screen, swipe (or j/k, ↓/↑, PgDn/PgUp) for the
/// next story; each story pages sideways (h/l, ←/→, Home/End).
struct FeedScreen: View {
    @Bindable var model: FeedModel
    @State private var commentsStory: Story?
    @State private var webPage: IdentifiedURL?
    @State private var showsShortcuts = false
    @State private var showsSettings = false
    @State private var keys = KeyInterpreter()
    @State private var savedFeedback = 0

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                Color.black.ignoresSafeArea()
                if case .failed(let message) = model.phase {
                    failure(message)
                } else if model.phase != .loaded && model.stories.isEmpty {
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                        .accessibilityLabel("Loading")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    pager(insets: proxy.safeAreaInsets)
                }
                FeedHeader(model: model, showsShortcuts: $showsShortcuts, showsSettings: $showsSettings)
                    .padding(.top, proxy.safeAreaInsets.top + 6)
                    .padding(.horizontal, 16)
                    .ignoresSafeArea(edges: .top)
            }
        }
        .task { await model.loadIfNeeded() }
        // Before the other presentations, so they do not inherit its `openURL`.
        .webSheet($webPage)
        .commentsPresentation(item: $commentsStory)
        .sheet(isPresented: $showsShortcuts) {
            ShortcutsSheet()
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView()
        }
        .sensoryFeedback(.success, trigger: savedFeedback)
        .pagerKeys(isActive: !isCovered, handle: handleKey)
        #if DEBUG
        .onChange(of: model.phase) { _, phase in
            guard phase == .loaded, DebugLaunch.feed == nil || DebugLaunch.feed == model.feed else {
                return
            }
            if DebugLaunch.opensComments, let story = model.currentStory {
                commentsStory = story.discussionStory
            }
            showsShortcuts = DebugLaunch.showsShortcuts
            showsSettings = DebugLaunch.showsSettings
        }
        #endif
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #else
        // Without a title of its own, the window kept the title of a closed sheet ("7 comments").
        .navigationTitle(model.feed.title)
        #endif
    }

    private func pager(insets: EdgeInsets) -> some View {
        let actions = StoryActions(
            openComments: { commentsStory = $0.discussionStory },
            openWeb: { webPage = IdentifiedURL(url: $0) }
        )
        return Pager(axis: .vertical, ids: model.stories.map(\.id) + [FeedModel.endID], position: $model.currentID) { id in
            if let story = model.stories.first(where: { $0.id == id }) {
                StoryPager(model: model, content: model.content(for: story), insets: insets, actions: actions)
            } else {
                CaughtUpPage(model: model, insets: insets)
            }
        }
        .scrollEdgeEffectHidden(true, for: .all)
        .ignoresSafeArea()
        .onChange(of: model.currentID) { _, id in
            model.storyDidAppear(id)
        }
    }

    private func failure(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Could not load \(model.feed.title)", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Try again") {
                Task { await model.reload() }
            }
            .buttonStyle(.glassProminent)
        }
        .foregroundStyle(.white)
    }

    // MARK: Keyboard

    /// Comments, a web page or a sheet is on top; keys belong to it.
    private var isCovered: Bool {
        commentsStory != nil || webPage != nil || showsShortcuts || showsSettings
    }

    private func handleKey(_ input: KeyInput, isRepeat: Bool) -> Bool {
        guard let command = keys.command(for: input, isRepeat: isRepeat) else {
            return false
        }
        switch command {
        case .next: model.moveStory(by: 1)
        case .previous: model.moveStory(by: -1)
        case .first: model.moveToStory(atStart: true)
        case .last: model.moveToStory(atStart: false)
        case .nextPage: model.movePage(by: 1)
        case .previousPage: model.movePage(by: -1)
        case .firstPage: model.moveToPage(atStart: true)
        case .lastPage: model.moveToPage(atStart: false)
        case .character("g"): break
        case .character("c"):
            if let story = model.currentStory {
                commentsStory = story.discussionStory
            }
        case .character("o"):
            if let story = model.currentStory {
                webPage = IdentifiedURL(url: story.url ?? story.discussionURL)
            }
        case .character("s"):
            if let story = model.currentStory, model.toggleSaved(story) {
                savedFeedback += 1
            }
        case .character("r"):
            Task { await model.reload() }
        case .character("?"):
            showsShortcuts = true
        case .close, .character:
            return false
        }
        return true
    }
}

extension View {
    /// Comments fill the screen on iPhone and iPad, so their pager feels like the feed.
    /// On the Mac they open in a large sheet.
    func commentsPresentation(item: Binding<Story?>) -> some View {
        #if os(iOS)
        fullScreenCover(item: item) { story in
            CommentsScreen(story: story)
        }
        #else
        sheet(item: item) { story in
            CommentsScreen(story: story)
        }
        #endif
    }
}

/// Glass header: feed name with the position in the batch, the Past day switcher, refresh.
struct FeedHeader: View {
    let model: FeedModel
    @Binding var showsShortcuts: Bool
    @Binding var showsSettings: Bool
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        // The Past feed also has the day here. On an iPhone the title does not fit next to it,
        // and with large text the weekday does not either.
        ViewThatFits(in: .horizontal) {
            bar(showsTitle: true)
            bar(showsTitle: false)
            bar(showsTitle: false, showsWeekday: false)
        }
        .barTypeSize()
        .environment(\.colorScheme, .dark)
    }

    private func bar(showsTitle: Bool, showsWeekday: Bool = true) -> some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: model.feed.systemImage)
                        .accessibilityLabel(model.feed.title)
                        .accessibilityHidden(showsTitle)
                    if showsTitle {
                        Text(model.feed.title)
                            .fontWeight(.semibold)
                    }
                    if let position = model.position {
                        Text("\(position.number) / \(position.count)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("\(position.number) of \(position.count)")
                            .accessibilityIdentifier("feed-position")
                    }
                }
                .lineLimit(1)
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .glassEffect(.regular, in: .capsule)

                if model.feed == .past {
                    dayPicker(showsWeekday: showsWeekday)
                }

                Spacer(minLength: 0)

                if sizeClass == .regular {
                    // Not the "keyboard" symbol: with it, this glass button got no taps on the
                    // iPad Pro 11-inch in portrait (13-inch and landscape were fine).
                    Button("Keyboard shortcuts", systemImage: "command") {
                        showsShortcuts = true
                    }
                    .labelStyle(.iconOnly)
                    .barIconButton()
                }
                #if os(iOS)
                Button("Settings", systemImage: "gearshape") {
                    showsSettings = true
                }
                .labelStyle(.iconOnly)
                .barIconButton()
                #endif
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await model.reload() }
                }
                .labelStyle(.iconOnly)
                .barIconButton()
            }
        }
    }

    private func dayPicker(showsWeekday: Bool) -> some View {
        let day = Date.FormatStyle.dateTime.day().month(.abbreviated)
        return HStack(spacing: 0) {
            dayButton("Previous day", systemImage: "chevron.left", days: -1)
            Text(model.day.formatted(showsWeekday ? day.weekday(.abbreviated) : day))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .frame(minWidth: showsWeekday ? 90 : nil)
                .padding(.vertical, 9)
            dayButton("Next day", systemImage: "chevron.right", days: 1)
                .disabled(Calendar.current.isDateInToday(model.day))
        }
        .fixedSize()
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    /// The whole end of the capsule takes the tap, not only the thin arrow.
    private func dayButton(_ title: String, systemImage: String, days: Int) -> some View {
        Button {
            Task { await model.changeDay(by: days) }
        } label: {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .frame(width: 32)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
