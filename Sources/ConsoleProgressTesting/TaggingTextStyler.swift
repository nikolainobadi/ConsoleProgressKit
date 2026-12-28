import Foundation

/// A ``TextStyler`` for tests that wraps text as `<name>text</name>`, using the style's `name`, and links as
/// `<link to="address">text</link>`.
///
/// Compare a full tagged message to check that each piece got the right style and that no span
/// sits inside another.
public struct TaggingTextStyler: TextStyler {
    public init() {}

    public func styled(_ text: String, as style: TextStyle) -> String {
        return "<\(style.name)>\(text)</\(style.name)>"
    }

    /// Tags `text` with the address of `url`. The fallback is left out; check it with `PlainTextStyler`.
    public func link(_ text: String, to url: URL, fallback: String) -> String {
        return "<link to=\"\(url.absoluteString)\">\(text)</link>"
    }
}
