import Testing
@testable import Sequence93

struct OrderNavigationTests {
    // -1 is an end-of-song marker, -2 a separator, and 9 isn't a pattern.
    private let navigation = OrderNavigation(orders: [0, -2, 1, 9, 2, -1], patternCount: 3)

    @Test func nextSkipsSeparatorsAndMissingPatterns() {
        #expect(navigation.next(after: 0) == 2)
        #expect(navigation.next(after: 2) == 4)
    }

    @Test func nextStopsAtTheEndMarker() {
        #expect(navigation.next(after: 4) == nil)
    }

    @Test func previousRestartsTheOrderWhenWellIntoIt() {
        #expect(navigation.previous(from: 4, row: 10) == 4)
    }

    @Test func previousGoesBackFromTheStartOfAnOrder() {
        #expect(navigation.previous(from: 4, row: 1) == 2)
        #expect(navigation.previous(from: 0, row: 1) == 0)
    }
}
