import XCTest
@testable import Still

final class StillLinkTests: XCTestCase {
    func testRoundTrip() {
        let id = UUID()
        let url = StillLink.nfcURL(for: id)
        XCTAssertEqual(url.absoluteString, "still://nfc?id=\(id.uuidString)")
        XCTAssertEqual(StillLink.cardID(from: url), id)
    }

    func testAcceptsLowercaseUUIDAndScheme() {
        let id = UUID()
        let url = URL(string: "STILL://NFC?id=\(id.uuidString.lowercased())")!
        XCTAssertEqual(StillLink.cardID(from: url), id)
    }

    func testRejectsMalformedLinks() {
        let id = UUID().uuidString
        let bad = [
            "https://nfc?id=\(id)",
            "still://card?id=\(id)",
            "still://nfc/extra?id=\(id)",
            "still://nfc?id=not-a-uuid",
            "still://nfc?id=",
            "still://nfc",
            "still://nfc?card=\(id)",
            "still://nfc?id=\(id)&id=\(id)",
            "still://nfc?id=\(id)&x=1",
            "still://nfc?id=\(id)#frag",
            "still://nfc:80?id=\(id)",
            "still://user@nfc?id=\(id)",
            "still://nfc?id=\(id.replacingOccurrences(of: "-", with: ""))"
        ]
        for string in bad {
            guard let url = URL(string: string) else { continue }
            XCTAssertNil(StillLink.cardID(from: url), string)
        }
    }
}
