import Testing
import Foundation
@testable import ConsoleProgressKit

struct TextStylerLinkTests {
    @Test
    func `A styler without its own links returns the fallback`() throws {
        let sut = makeSUT()
        let fallback = "https://example.com/results"
        let url = try #require(URL(string: fallback))

        #expect(sut.link("Open results", to: url, fallback: fallback) == fallback)
    }
}

// MARK: - Test Doubles
private extension TextStylerLinkTests {
    struct StylerWithoutLinks: TextStyler {
        func styled(_ text: String, as style: TextStyle) -> String {
            return text
        }
    }
}

// MARK: - SUT
private extension TextStylerLinkTests {
    func makeSUT() -> any TextStyler {
        return StylerWithoutLinks()
    }
}
