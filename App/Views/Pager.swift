import SwiftUI

/// A paging scroll view with one page per screen, used for stories (vertical), story pages
/// (horizontal), comment threads (vertical) and the comments in a thread (horizontal).
///
/// `position` is the source of truth. Only a scroll changes it: when a swipe (or an animated
/// jump) comes to rest, the pager works out the page from the scroll offset (offset ÷ page size)
/// and writes it to `position`. When the offset changes for any other reason (a rotation, a
/// resized window, new content), the pager scrolls `position` back on screen. When code changes
/// `position` (keys, "load more", launch arguments), the pager scrolls there through
/// `ScrollViewReader`.
///
/// It does not use `scrollPosition(id:)`: in the horizontal pagers, which sit inside the
/// vertical one, SwiftUI finds no scroll targets and reports nil after every swipe, so the page
/// dots stayed on the first page.
struct Pager<Page: View>: View {
    let axis: Axis
    let ids: [Int]
    @Binding var position: Int?
    @ViewBuilder let page: (Int) -> Page
    /// Index of the page the scroll offset points at.
    @State private var offsetIndex = 0
    @State private var isScrolling = false

    var body: some View {
        let axis = axis
        ScrollViewReader { scroller in
            ScrollView(axis == .vertical ? .vertical : .horizontal) {
                if axis == .vertical {
                    LazyVStack(spacing: 0) { pages }
                        .scrollTargetLayout()
                } else {
                    LazyHStack(spacing: 0) { pages }
                        .scrollTargetLayout()
                }
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: PagerOffset.self) { geometry in
                PagerOffset(geometry, axis: axis)
            } action: { old, new in
                offsetIndex = new.index
                if !isScrolling, new != old {
                    // After a size change the old offset points between pages: always realign.
                    scroll(scroller, to: position, realign: new.pageLength != old.pageLength)
                }
            }
            .onScrollPhaseChange { old, new in
                isScrolling = new.isScrolling
                // Only the end of a scroll commits. SwiftUI also calls this once at the start
                // (idle → idle); committing then would overwrite a start page that the pager has
                // not scrolled to yet.
                if old.isScrolling, !new.isScrolling {
                    commit()
                }
            }
            .onChange(of: position) { _, id in
                scroll(scroller, to: id)
            }
            .onChange(of: ids) { _, _ in
                scroll(scroller, to: position)
            }
            .task {
                scroll(scroller, to: position)
            }
        }
    }

    private var pages: some View {
        ForEach(ids, id: \.self) { id in
            page(id)
                .containerRelativeFrame([.horizontal, .vertical])
                .id(id)
        }
    }

    /// Writes the page on screen to `position`. Called only at rest, so a swipe that goes back,
    /// or an animated jump over several pages, does not report the pages on the way.
    private func commit() {
        guard ids.indices.contains(offsetIndex), ids[offsetIndex] != position else {
            return
        }
        position = ids[offsetIndex]
    }

    /// Scrolls to the page `id`, unless the offset already points at it. `realign` also scrolls
    /// when it does, to fix an offset that sits between pages.
    private func scroll(_ scroller: ScrollViewProxy, to id: Int?, realign: Bool = false) {
        guard let id, let index = ids.firstIndex(of: id), realign || index != offsetIndex else {
            return
        }
        scroller.scrollTo(id, anchor: axis == .vertical ? .top : .leading)
    }
}

/// The page a scroll offset points at, and the page size it was measured with.
struct PagerOffset: Equatable {
    let index: Int
    let pageLength: CGFloat

    init(_ geometry: ScrollGeometry, axis: Axis) {
        let offset: CGFloat
        if axis == .vertical {
            pageLength = geometry.containerSize.height
            offset = geometry.contentOffset.y + geometry.contentInsets.top
        } else {
            pageLength = geometry.containerSize.width
            offset = geometry.contentOffset.x + geometry.contentInsets.leading
        }
        index = pageLength > 0 ? max(Int((offset / pageLength).rounded()), 0) : 0
    }
}
