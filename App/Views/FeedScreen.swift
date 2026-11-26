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
    @State private var pendingG: Date?
    @State private var visibleStory: Int?
    @FocusState private var isFocused: Bool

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
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    pager(insets: proxy.safeAreaInsets)
                }
                FeedHeader(model: model, showsShortcuts: $showsShortcuts)
                    .padding(.top, proxy.safeAreaInsets.top + 6)
                    .padding(.horizontal, 16)
                    .ignoresSafeArea(edges: .top)
            }
        }
        .task { await model.loadIfNeeded() }
        .sheet(item: $commentsStory) { story in
            CommentsSheet(story: story)
        }
        .sheet(item: $webPage) { page in
            WebSheet(url: page.url)
        }
        .sheet(isPresented: $showsShortcuts) {
            ShortcutsSheet()
        }
        .environment(\.openURL, OpenURLAction { url in
            webPage = IdentifiedURL(url: url)
            return .handled
        })
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        #if DEBUG
        .onChange(of: model.phase) { _, phase in
            guard phase == .loaded, DebugLaunch.feed == nil || DebugLaunch.feed == model.feed else {
                return
            }
            if DebugLaunch.opensComments, let story = model.currentStory {
                commentsStory = story.discussionStory
            }
            showsShortcuts = DebugLaunch.showsShortcuts
        }
        #endif
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        #if os(iOS)
        .toolbar(.hidden, for: .navigationBar)
        #endif
    }

    private func pager(insets: EdgeInsets) -> some View {
        let actions = StoryActions(
            openComments: { commentsStory = $0.discussionStory },
            openWeb: { webPage = IdentifiedURL(url: $0) }
        )
        return ScrollViewReader { scroller in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(model.stories) { story in
                        StoryPager(model: model, content: model.content(for: story), insets: insets, actions: actions)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .id(story.id)
                    }
                    CaughtUpPage(model: model)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .id(FeedModel.endID)
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $visibleStory)
            .scrollIndicators(.hidden)
            .scrollEdgeEffectHidden(true, for: .all)
            .ignoresSafeArea()
            // Swipes write `visibleStory`; keys, "load more" and launch arguments write the model.
            .onChange(of: visibleStory) { _, id in
                if let id, id != model.currentID {
                    model.currentID = id
                }
            }
            .onChange(of: model.currentID) { _, id in
                if let id, id != visibleStory {
                    scroller.scrollTo(id, anchor: .top)
                    visibleStory = id
                }
                model.storyDidAppear(id)
            }
            .task {
                if let id = model.currentID, id != visibleStory {
                    scroller.scrollTo(id, anchor: .top)
                    visibleStory = id
                }
            }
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

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let shift = press.modifiers.contains(.shift)
        switch press.key {
        case .downArrow, .pageDown:
            model.moveStory(by: 1)
            return .handled
        case .upArrow, .pageUp:
            model.moveStory(by: -1)
            return .handled
        case .space:
            model.moveStory(by: shift ? -1 : 1)
            return .handled
        case .leftArrow:
            model.movePage(by: -1)
            return .handled
        case .rightArrow:
            model.movePage(by: 1)
            return .handled
        case .home:
            model.moveToPage(atStart: true)
            return .handled
        case .end:
            model.moveToPage(atStart: false)
            return .handled
        default:
            break
        }
        guard press.modifiers.subtracting(.shift).isEmpty else {
            return .ignored
        }
        switch press.characters {
        case "j":
            model.moveStory(by: 1)
        case "k":
            model.moveStory(by: -1)
        case "h":
            model.movePage(by: -1)
        case "l":
            model.movePage(by: 1)
        case "0", "^":
            model.moveToPage(atStart: true)
        case "$":
            model.moveToPage(atStart: false)
        case "G":
            model.moveToStory(atStart: false)
        case "g":
            // Vim's "gg": two g presses jump to the first story.
            if let pendingG, Date.now.timeIntervalSince(pendingG) < 0.8 {
                model.moveToStory(atStart: true)
                self.pendingG = nil
            } else {
                pendingG = .now
            }
        case "c":
            if let story = model.currentStory {
                commentsStory = story.discussionStory
            }
        case "o":
            if let story = model.currentStory {
                webPage = IdentifiedURL(url: story.url ?? story.discussionURL)
            }
        case "r":
            Task { await model.reload() }
        case "?":
            showsShortcuts = true
        default:
            return .ignored
        }
        return .handled
    }
}

/// Glass header: feed name with the position in the batch, the Past day switcher, refresh.
struct FeedHeader: View {
    let model: FeedModel
    @Binding var showsShortcuts: Bool
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: model.feed.systemImage)
                    Text(model.feed.title)
                        .fontWeight(.semibold)
                    if let position = model.positionText {
                        Text(position)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .glassEffect(.regular, in: .capsule)

                if model.feed == .past {
                    dayPicker
                }

                Spacer(minLength: 0)

                if sizeClass == .regular {
                    Button("Keyboard shortcuts", systemImage: "keyboard") {
                        showsShortcuts = true
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                }
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await model.reload() }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private var dayPicker: some View {
        HStack(spacing: 4) {
            Button("Previous day", systemImage: "chevron.left") {
                Task { await model.changeDay(by: -1) }
            }
            Text(model.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 90)
            Button("Next day", systemImage: "chevron.right") {
                Task { await model.changeDay(by: 1) }
            }
            .disabled(Calendar.current.isDateInToday(model.day))
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}
