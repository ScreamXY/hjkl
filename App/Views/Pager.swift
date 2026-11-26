import SwiftUI

/// A paging scroll view with one page per screen, used for stories (vertical), story pages
/// (horizontal), comment threads (vertical) and the comments in a thread (horizontal).
///
/// The pager works out the page on screen from the scroll offset (offset ÷ page size) and writes
/// it to `position` when the scroll comes to rest. It does not use `scrollPosition(id:)`: in the
/// horizontal pagers, which sit inside the vertical one, SwiftUI finds no scroll targets and
/// reports nil after every swipe, so the page dots stayed on the first page.
/// When code changes `position` (keys, "load more", launch arguments), the pager scrolls there
/// through `ScrollViewReader`. After a rotation or a resized window it puts the same page back.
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
                if new.pageLength != old.pageLength {
                    restore(scroller)
                } else if new.index != old.index, !isScrolling {
                    commit()
                }
            }
            .onScrollPhaseChange { old, new in
                isScrolling = new.isScrolling
                // SwiftUI also calls this once at the start (idle → idle). Committing then would
                // overwrite a start page that the pager has not scrolled to yet.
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

    private func scroll(_ scroller: ScrollViewProxy, to id: Int?) {
        guard let id, let index = ids.firstIndex(of: id), index != offsetIndex else {
            return
        }
        scroller.scrollTo(id, anchor: anchor)
    }

    /// The page size changed (rotation, window size): the old offset now points between pages.
    private func restore(_ scroller: ScrollViewProxy) {
        guard let id = position, ids.contains(id) else {
            return
        }
        scroller.scrollTo(id, anchor: anchor)
    }

    private var anchor: UnitPoint {
        axis == .vertical ? .top : .leading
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
