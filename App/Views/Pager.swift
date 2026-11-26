import SwiftUI

/// A paging scroll view with one page per screen, used for stories (vertical), story pages
/// (horizontal), comment threads (vertical) and the comments in a thread (horizontal).
///
/// Swipes write `position`. When code changes `position` (keys, "load more", launch arguments),
/// the pager scrolls there through `ScrollViewReader`. That also works for a start page other
/// than 0, where `scrollPosition` alone can show the wrong page.
struct Pager<Page: View>: View {
    let axis: Axis
    let ids: [Int]
    @Binding var position: Int?
    @ViewBuilder let page: (Int) -> Page
    @State private var visible: Int?

    var body: some View {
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
            .scrollPosition(id: $visible)
            .scrollIndicators(.hidden)
            .onChange(of: visible) { _, id in
                if let id, id != position {
                    position = id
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

    private func scroll(_ scroller: ScrollViewProxy, to id: Int?) {
        guard let id, id != visible, ids.contains(id) else {
            return
        }
        scroller.scrollTo(id, anchor: axis == .vertical ? .top : .leading)
        visible = id
    }
}
