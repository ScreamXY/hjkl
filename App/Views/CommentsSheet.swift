import SwiftUI

/// The whole thread in a sheet, like Instagram's comments. Tap a comment to collapse it;
/// the floating button jumps to the next top-level thread.
struct CommentsSheet: View {
    let story: Story
    @State private var comments: [Comment]?
    @State private var failed = false
    @State private var collapsed: Set<Int> = []
    @State private var visibleIDs: [Int] = []
    @State private var webPage: IdentifiedURL?
    @Environment(\.dismiss) private var dismiss

    private var rows: [CommentRow] {
        CommentTree.rows(for: comments ?? [], collapsed: collapsed)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        header
                        if let comments {
                            if comments.isEmpty {
                                Text("No comments yet.")
                                    .foregroundStyle(.secondary)
                                    .padding()
                            }
                            ForEach(rows) { row in
                                CommentRowView(row: row, isOP: row.comment.author == story.author && story.author != nil)
                                    .id(row.id)
                                    .contentShape(.rect)
                                    .onTapGesture {
                                        toggle(row.comment.id)
                                    }
                            }
                        } else if failed {
                            ContentUnavailableView("Could not load the comments", systemImage: "wifi.exclamationmark")
                        } else {
                            ProgressView()
                                .frame(maxWidth: .infinity)
                                .padding(40)
                        }
                    }
                    .scrollTargetLayout()
                }
                .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.1) { ids in
                    visibleIDs = ids
                }
                .overlay(alignment: .bottomTrailing) {
                    if comments?.isEmpty == false {
                        Button {
                            jumpToNextThread(proxy)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.title3.weight(.semibold))
                                .frame(width: 30, height: 30)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .controlSize(.large)
                        .keyboardShortcut("n", modifiers: [])
                        .accessibilityLabel("Next thread")
                        .padding(20)
                    }
                }
            }
            .navigationTitle("\(story.commentCount ?? comments?.reduce(0) { $0 + 1 + $1.descendantCount } ?? 0) comments")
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
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: story.discussionURL)
                }
            }
        }
        .task {
            comments = await Services.shared.comments(for: story)
            failed = comments == nil
        }
        .environment(\.openURL, OpenURLAction { url in
            webPage = IdentifiedURL(url: url)
            return .handled
        })
        .sheet(item: $webPage) { page in
            WebSheet(url: page.url)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 680, minHeight: 640, idealHeight: 800)
        #endif
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(story.title)
                .font(.headline)
            Text(story.metaText)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let html = story.textHTML, story.kind != .comment {
                Text(HNHTML.blocks(from: html).map(\.attributedText).reduce(AttributedString()) { $0 + ($0.characters.isEmpty ? "" : "\n\n") + $1 })
                    .font(.callout)
                    .padding(.top, 6)
            }
        }
        .padding(16)
    }

    private func toggle(_ id: Int) {
        withAnimation(.snappy) {
            if collapsed.contains(id) {
                collapsed.remove(id)
            } else {
                collapsed.insert(id)
            }
        }
    }

    private func jumpToNextThread(_ proxy: ScrollViewProxy) {
        let rows = rows
        let topLevel = rows.filter { $0.depth == 0 }.map(\.id)
        let firstVisible = visibleIDs.compactMap { id in rows.firstIndex { $0.id == id } }.min()
        let currentThread = firstVisible.map { rows[$0].threadID }
        let next: Int?
        if let currentThread, let index = topLevel.firstIndex(of: currentThread) {
            next = topLevel.indices.contains(index + 1) ? topLevel[index + 1] : nil
        } else {
            next = topLevel.first
        }
        if let next {
            withAnimation(.snappy) {
                proxy.scrollTo(next, anchor: .top)
            }
        }
    }
}

struct CommentRowView: View {
    let row: CommentRow
    let isOP: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if row.depth > 0 {
                Capsule()
                    .fill(Theme.depthColors[(row.depth - 1) % Theme.depthColors.count].opacity(0.7))
                    .frame(width: 2.5)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(row.comment.author ?? "[deleted]")
                        .fontWeight(.semibold)
                        .foregroundStyle(isOP ? Color.hnOrange : .primary)
                    if isOP {
                        Text("OP")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(Color.hnOrange)
                    }
                    if let date = row.comment.date {
                        Text(date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if row.isCollapsed {
                        Text("+\(row.comment.descendantCount)")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: .capsule)
                    }
                }
                .font(.footnote)

                if !row.isCollapsed {
                    if row.comment.isRemoved {
                        Text("[deleted]")
                            .foregroundStyle(.tertiary)
                    } else {
                        ForEach(Array(HNHTML.blocks(from: row.comment.textHTML ?? "").enumerated()), id: \.offset) { _, block in
                            Text(block.attributedText)
                                .font(block.kind == .code ? .system(.footnote, design: .monospaced) : .callout)
                                .italic(block.kind == .quote)
                                .foregroundStyle(block.kind == .quote ? .secondary : .primary)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
        .padding(.leading, 16 + CGFloat(max(row.depth - 1, 0)) * 12)
        .padding(.trailing, 16)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            if row.depth == 0 {
                Divider().padding(.leading, 16)
            }
        }
    }
}
