import Foundation
import Testing
@testable import Sequence93

/// None of these wait for audio, because CI machines may not have an output
/// device. A seek can't be heard before the test gives up the main actor.
@MainActor
struct PlayerSessionTests {
    private let session = PlayerSession(defaults: Fixtures.defaults())

    init() throws {
        session.volume = 0
        try session.load(Fixtures.mod(title: "one"))
    }

    @Test func seekingToATimeDoesNotJumpBackBeforeItIsHeard() {
        session.seek(toSeconds: 5)
        session.updatePlaybackState()

        #expect(session.elapsedSeconds == 5)
    }

    @Test func seekingToARowDoesNotJumpBackBeforeItIsHeard() {
        session.seek(order: 0, row: 32)
        session.updatePlaybackState()

        #expect(session.rowIndex == 32)
    }
}
