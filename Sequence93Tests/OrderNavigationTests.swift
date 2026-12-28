import OpenMPTKit
import Testing
@testable import Sequence93

struct OrderNavigationTests {
    // Plays orders 0, 2 and 4, entering 4 at row 16.
    private let navigation = OrderNavigation(rows: [(0, 0), (0, 1), (2, 0), (4, 16), (4, 17), (2, 5)].map {
        SongTimeline.Row(order: $0.0, pattern: 0, row: $0.1, startSeconds: 0)
    })

    @Test func nextSkipsOrdersThatNeverPlay() {
        #expect(navigation.next(after: 0) == .init(order: 2, row: 0))
        #expect(navigation.next(after: 2) == .init(order: 4, row: 16))
    }

    @Test func nextStopsAtTheLastOrder() {
        #expect(navigation.next(after: 4) == nil)
    }

    @Test func previousRestartsTheOrderWhenWellIntoIt() {
        #expect(navigation.previous(from: 4, row: 30) == .init(order: 4, row: 16))
    }

    @Test func previousGoesBackFromTheStartOfAnOrder() {
        #expect(navigation.previous(from: 4, row: 17) == .init(order: 2, row: 0))
        #expect(navigation.previous(from: 0, row: 1) == .init(order: 0, row: 0))
    }
}
