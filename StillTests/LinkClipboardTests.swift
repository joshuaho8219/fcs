import UIKit
import XCTest
@testable import Still

@MainActor
final class LinkClipboardTests: XCTestCase {
    private var pasteboard: UIPasteboard!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        pasteboard = UIPasteboard.withUniqueName()
        suiteName = "StillClipboardTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        UIPasteboard.remove(withName: pasteboard.name)
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testCopyIsDetectedThenCleared() {
        let card = UUID()
        LinkClipboard.copy(StillLink.nfcURL(for: card), cardID: card, pasteboard: pasteboard, defaults: defaults)
        XCTAssertTrue(LinkClipboard.holdsCopiedLink(for: card, pasteboard: pasteboard, defaults: defaults))
        XCTAssertFalse(LinkClipboard.holdsCopiedLink(for: UUID(), pasteboard: pasteboard, defaults: defaults))

        LinkClipboard.clearCopiedLink(for: card, pasteboard: pasteboard, defaults: defaults)
        XCTAssertFalse(pasteboard.hasStrings)
        XCTAssertFalse(LinkClipboard.holdsCopiedLink(for: card, pasteboard: pasteboard, defaults: defaults))
    }

    func testLaterCopyIsLeftAlone() {
        let card = UUID()
        LinkClipboard.copy(StillLink.nfcURL(for: card), cardID: card, pasteboard: pasteboard, defaults: defaults)
        pasteboard.string = "something else"
        XCTAssertFalse(LinkClipboard.holdsCopiedLink(for: card, pasteboard: pasteboard, defaults: defaults))
        LinkClipboard.clearCopiedLink(for: card, pasteboard: pasteboard, defaults: defaults)
        XCTAssertEqual(pasteboard.string, "something else")
    }

    func testGuardExpires() {
        let card = UUID()
        let copiedAt = Date()
        LinkClipboard.copy(StillLink.nfcURL(for: card), cardID: card, pasteboard: pasteboard, defaults: defaults, now: copiedAt)
        XCTAssertFalse(LinkClipboard.holdsCopiedLink(for: card, pasteboard: pasteboard, defaults: defaults,
                                                     now: copiedAt.addingTimeInterval(LinkClipboard.lifetime + 1)))
    }
}
