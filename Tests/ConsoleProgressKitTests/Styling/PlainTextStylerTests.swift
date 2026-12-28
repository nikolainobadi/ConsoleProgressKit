import Testing
import Foundation
@testable import ConsoleProgressKit

struct PlainTextStylerTests {
    @Test(arguments: [
        TextStyle.title,
        TextStyle.heading,
        TextStyle.added,
        TextStyle.deleted,
        TextStyle.muted,
        TextStyle.standout,
        TextStyle.success,
        TextStyle.warning,
        TextStyle.failure,
        TextStyle.command,
        TextStyle.url
    ])
    func `Every standard style leaves text unchanged`(style: TextStyle) {
        let sut = makeSUT()
        let text = "Build"

        #expect(sut.styled(text, as: style) == text)
    }

    @Test
    func `A link is replaced by its fallback`() throws {
        let sut = makeSUT()
        let fallback = "https://example.com/results"
        let url = try #require(URL(string: fallback))

        #expect(sut.link("Open results", to: url, fallback: fallback) == fallback)
    }
}

// MARK: - SUT
private extension PlainTextStylerTests {
    func makeSUT() -> PlainTextStyler {
        return PlainTextStyler()
    }
}
