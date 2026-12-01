import Foundation
import Testing
@testable import HjklCore

private func story(_ id: Int, text: String? = nil) -> Story {
    Story(id: id, kind: .story, title: "Story \(id)", url: URL(string: "https://e.com/\(id)"), date: Date(timeIntervalSince1970: 0), textHTML: text, rankedCommentIDs: text == nil ? [] : [1, 2, 3])
}

private func date(_ seconds: TimeInterval) -> Date {
    Date(timeIntervalSince1970: seconds)
}

@Suite struct SeenListSyncTests {
    @Test func readsTheOldPlainArrayFormat() throws {
        let list = try JSONDecoder().decode(SeenList.self, from: Data("[3,1,2]".utf8))
        #expect(list.ids == [3, 1, 2])
        #expect(list.resetAt == nil)
    }

    @Test func roundTripsWithResetDate() throws {
        var list = SeenList.forgotten(at: date(50))
        list.insert(4)
        let decoded = try JSONDecoder().decode(SeenList.self, from: JSONEncoder().encode(list))
        #expect(decoded == list)
        #expect(decoded.resetAt == date(50))
    }

    @Test func mergeIsTheUnion() {
        let merged = SeenList(ids: [5, 1, 3]).merged(with: SeenList(ids: [2, 3, 4]))
        #expect(merged.all == [1, 2, 3, 4, 5])
        #expect(SeenList(ids: [2, 3, 4]).merged(with: SeenList(ids: [5, 1, 3])).all == merged.all)
    }

    @Test func aMergeThatAddsNothingKeepsTheList() {
        let list = SeenList(ids: [5, 1, 3])
        #expect(list.merged(with: SeenList(ids: [3, 5])) == list)
    }

    @Test func theLaterResetWins() {
        let forgotten = SeenList(ids: [9], resetAt: date(100))
        let old = SeenList(ids: [1, 2, 3], resetAt: date(10))
        #expect(old.merged(with: forgotten) == forgotten)
        #expect(forgotten.merged(with: old) == forgotten)
        #expect(SeenList(ids: [1, 2]).merged(with: forgotten) == forgotten)
    }

    @Test func aFullUnionKeepsTheNewestIds() {
        let low = SeenList(ids: Array(0..<SeenList.capacity))
        let high = SeenList(ids: Array(SeenList.capacity..<(SeenList.capacity + 10)))
        let merged = low.merged(with: high)
        #expect(merged.ids.count == SeenList.capacity)
        #expect(!merged.contains(9))
        #expect(merged.contains(10))
        #expect(merged.contains(SeenList.capacity + 9))
    }
}

@Suite struct SavedListSyncTests {
    @Test func readsListsWithoutRemovals() throws {
        let json = #"{"items":[{"story":{"id":1,"kind":"story","title":"A","date":0,"rankedCommentIDs":[]},"savedAt":10}]}"#
        let list = try JSONDecoder().decode(SavedList.self, from: Data(json.utf8))
        #expect(list.stories.map(\.id) == [1])
        #expect(list.removals.isEmpty)
    }

    @Test func unsavingRemembersTheRemoval() {
        var list = SavedList()
        list.toggle(story(1), at: date(10))
        list.toggle(story(1), at: date(20))
        #expect(list.items.isEmpty)
        #expect(list.removals == [SavedRemoval(id: 1, removedAt: date(20))])
        list.toggle(story(1), at: date(30))
        #expect(list.contains(1))
    }

    @Test func mergesSavesOfBothDevicesNewestFirst() {
        var phone = SavedList()
        phone.toggle(story(1), at: date(10))
        phone.toggle(story(3), at: date(30))
        var mac = SavedList()
        mac.toggle(story(2), at: date(20))
        #expect(phone.merged(with: mac).stories.map(\.id) == [3, 2, 1])
        #expect(mac.merged(with: phone) == phone.merged(with: mac))
    }

    @Test func aRemovalOnAnotherDeviceRemovesTheStory() {
        var phone = SavedList()
        phone.toggle(story(1), at: date(10))
        var mac = phone
        mac.toggle(story(1), at: date(20))
        let merged = phone.merged(with: mac)
        #expect(!merged.contains(1))
        #expect(merged.removals.map(\.id) == [1])
    }

    @Test func aLaterSaveBeatsAnEarlierRemoval() {
        var phone = SavedList()
        phone.toggle(story(1), at: date(10))
        phone.toggle(story(1), at: date(20))
        var mac = SavedList()
        mac.toggle(story(1), at: date(30))
        let merged = phone.merged(with: mac)
        #expect(merged.contains(1))
        #expect(merged.removals.isEmpty)
    }

    @Test func theLocalCopyWinsATie() {
        var phone = SavedList()
        phone.toggle(story(1, text: "<p>Ask HN</p>"), at: date(10))
        let synced = phone.compacted(byteLimit: 100_000)
        #expect(synced.items[0].story.textHTML == nil)
        #expect(synced.items[0].story.rankedCommentIDs.isEmpty)
        #expect(phone.merged(with: synced) == phone)
    }

    @Test func compactingDropsTheOldestSavesToFit() throws {
        var list = SavedList()
        for id in 1...200 {
            list.toggle(story(id), at: date(Double(id)))
        }
        let full = try JSONEncoder().encode(list).count
        let compact = list.compacted(byteLimit: full / 2)
        #expect(try JSONEncoder().encode(compact).count <= full / 2)
        #expect(compact.items.first?.id == 200)
        #expect(compact.items.count < 200)
        // Leaving a save out of the synced copy does not remove it here.
        #expect(list.merged(with: compact).items.count == 200)
    }
}
