import Foundation
import Testing
@testable import HjklCore

func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

@Suite struct FirebaseTests {
    @Test func decodesLinkStory() throws {
        let item = try JSONDecoder().decode(FirebaseItem.self, from: fixture("firebase-story"))
        let story = try #require(item.story)
        #expect(story.kind == .story)
        #expect(story.domain == "nextcloud.com")
        #expect(story.points == 198)
        #expect(story.commentCount == 81)
        #expect(story.rankedCommentIDs.first == 50656174)
        #expect(story.shareURL == story.url)
    }

    @Test func decodesTextPost() throws {
        let item = try JSONDecoder().decode(FirebaseItem.self, from: fixture("firebase-ask"))
        let story = try #require(item.story)
        #expect(story.kind == .ask)
        #expect(story.url == nil)
        #expect(story.textHTML?.isEmpty == false)
        #expect(story.shareURL.absoluteString == "https://news.ycombinator.com/item?id=50655664")
    }

    @Test func skipsDeletedAndDeadItems() throws {
        let deleted = try JSONDecoder().decode(FirebaseItem.self, from: Data(#"{"id":1,"deleted":true,"type":"story"}"#.utf8))
        let dead = try JSONDecoder().decode(FirebaseItem.self, from: Data(#"{"id":2,"dead":true,"type":"story","title":"x"}"#.utf8))
        #expect(deleted.story == nil)
        #expect(dead.story == nil)
        #expect(try JSONDecoder().decode(FirebaseItem?.self, from: Data("null".utf8)) == nil)
    }

    @Test func onlyWebLinksOpenInTheWebSheet() throws {
        #expect(try #require(URL(string: "https://example.com/a")).isWebLink)
        #expect(try #require(URL(string: "HTTP://example.com")).isWebLink)
        #expect(try !#require(URL(string: "mailto:someone@example.com")).isWebLink)
        #expect(try !#require(URL(string: "tel:+41000000000")).isWebLink)
    }

    @Test func classifiesKinds() {
        #expect(Story.kind(type: "story", title: "Show HN: A thing") == .show)
        #expect(Story.kind(type: "story", title: "Ask HN: Why?") == .ask)
        #expect(Story.kind(type: "job", title: "Acme is hiring") == .job)
        #expect(Story.kind(type: "story", title: "Showing HN") == .story)
    }
}

/// Answers item requests without the network: ids below 100 load, 404 is a missing item
/// (Firebase answers "null"), every other id fails like a lost connection.
final class StubItemProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url, let id = Int(url.deletingPathExtension().lastPathComponent), id < 100 || id == 404,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let body = id == 404 ? "null" : #"{"id":\#(id),"type":"story","title":"Story \#(id)","time":1}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite struct StoryBatchTests {
    let client: HNClient = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubItemProtocol.self]
        return HNClient(session: URLSession(configuration: configuration))
    }()

    @Test func reportsItemsThatFailedToLoad() async {
        let batch = await client.stories([3, 500, 1, 404, 600])
        #expect(batch.stories.map(\.id) == [3, 1])
        #expect(batch.failedIDs == [500, 600])
        #expect((batch.error as? URLError)?.code == .notConnectedToInternet)
    }

    @Test func missingItemsAreNotFailures() async {
        let batch = await client.stories([404, 2])
        #expect(batch.stories.map(\.id) == [2])
        #expect(batch.failedIDs.isEmpty)
        #expect(batch.error == nil)
    }
}

@Suite struct AlgoliaTests {
    @Test func decodesStorySearch() throws {
        let response = try JSONDecoder().decode(AlgoliaSearchResponse.self, from: fixture("algolia-search-stories"))
        let stories = response.hits.compactMap(\.story)
        #expect(stories.count == 2)
        #expect(stories[0].kind == .story)
        #expect(stories[0].points ?? 0 > 0)
        #expect(stories[0].url != nil)
    }

    @Test func decodesCommentSearch() throws {
        let response = try JSONDecoder().decode(AlgoliaSearchResponse.self, from: fixture("algolia-search-comments"))
        let comment = try #require(response.hits.first?.story)
        #expect(comment.kind == .comment)
        #expect(comment.storyID == 50654289)
        #expect(comment.discussionID == 50654289)
        #expect(comment.title.hasPrefix("Euro-Office"))
        #expect(comment.textHTML?.contains("Mistral") == true)
    }

    @Test func decodesItemTreeAndRanksTopLevel() throws {
        let tree = try JSONDecoder().decode(AlgoliaItem.self, from: fixture("algolia-item-tree"))
        #expect(tree.children.count == 4)
        let ids = tree.children.map(\.id)
        let ranked = CommentTree.build(from: tree, rankedTopLevelIDs: ids.reversed())
        #expect(ranked.map(\.id) == ids.reversed())
        let unranked = CommentTree.build(from: tree)
        #expect(unranked.map(\.id) == ids)
    }

    @Test func endpointsEncodeFilters() {
        let start = Date(timeIntervalSince1970: 100)
        let end = Date(timeIntervalSince1970: 200)
        let url = HNEndpoint.stories(from: start, to: end, page: 1, hitsPerPage: 30).absoluteString
        #expect(url == "https://hn.algolia.com/api/v1/search?tags=story&numericFilters=created_at_i%3E%3D100%2Ccreated_at_i%3C200&page=1&hitsPerPage=30")
        #expect(HNEndpoint.latestComments(before: nil, hitsPerPage: 30).absoluteString == "https://hn.algolia.com/api/v1/search_by_date?tags=comment&hitsPerPage=30")
        #expect(HNEndpoint.item(8863).absoluteString == "https://hacker-news.firebaseio.com/v0/item/8863.json")
    }
}

@Suite struct CommentTreeTests {
    let tree = AlgoliaItem(id: 1, type: "story", author: "op", text: nil, children: [
        AlgoliaItem(id: 10, author: "a", text: "first", children: [
            AlgoliaItem(id: 11, author: "b", text: "reply", children: [
                AlgoliaItem(id: 12, author: "c", text: "deep"),
            ]),
            AlgoliaItem(id: 13, author: nil, text: nil),
        ]),
        AlgoliaItem(id: 20, author: nil, text: nil, children: [
            AlgoliaItem(id: 21, author: "d", text: "under a deleted comment"),
        ]),
    ])

    @Test func dropsRemovedLeavesButKeepsRemovedParents() {
        let comments = CommentTree.build(from: tree)
        #expect(comments.map(\.id) == [10, 20])
        #expect(comments[0].replies.map(\.id) == [11])
        #expect(comments[1].isRemoved)
        #expect(comments[0].descendantCount == 2)
    }

    @Test func countsOnlyReadableComments() {
        let comments = CommentTree.build(from: tree)
        // 10, 11, 12 and 21; the removed 20 stays only as the parent of 21.
        #expect(CommentTree.readableCount(comments) == 4)
        #expect(comments[1].descendantCount == 1)
    }

    @Test func flattensAndCollapses() {
        let comments = CommentTree.build(from: tree)
        let rows = CommentTree.rows(for: comments, collapsed: [])
        #expect(rows.map(\.id) == [10, 11, 12, 20, 21])
        #expect(rows.map(\.depth) == [0, 1, 2, 0, 1])
        #expect(rows.map(\.threadID) == [10, 10, 10, 20, 20])
        let collapsed = CommentTree.rows(for: comments, collapsed: [11])
        #expect(collapsed.map(\.id) == [10, 11, 20, 21])
        #expect(collapsed[1].isCollapsed)
    }
}
