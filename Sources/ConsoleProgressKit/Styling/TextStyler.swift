import Foundation

/// A type that applies a ``TextStyle`` to text.
///
/// Styles don't nest. Every styled span ends with a full reset, so text after an inner span loses
/// the outer style, and the inner span picks up any outer bold. Style adjacent pieces separately
/// and join the results. Nesting isn't detected at runtime.
public protocol TextStyler: Sendable {
    /// Applies `style` to `text`.
    ///
    /// - Parameters:
    ///   - text: The text to style.
    ///   - style: How the text should look.
    /// - Returns: The text in `style`, ready to write to the stream the styler was chosen for.
    func styled(_ text: String, as style: TextStyle) -> String

    /// Turns `text` into a clickable link to `url`, or returns `fallback` when the styler doesn't
    /// make links.
    ///
    /// Use links in final output and notes. Don't put one in an activity's title or detail, because
    /// a line that's too long for the terminal could be cut inside the link. Some terminals support
    /// color but not links, and usually show only `text`, so use text that makes sense by itself.
    ///
    /// - Parameters:
    ///   - text: The text to click. It's used exactly as passed, and may already be styled.
    ///   - url: The address the link opens.
    ///   - fallback: The text to show instead of the link, such as the plain address or path.
    /// - Returns: The link or `fallback`, ready to write to the stream the styler was chosen for.
    func link(_ text: String, to url: URL, fallback: String) -> String
}

// MARK: - Default Links
public extension TextStyler {
    /// Returns `fallback`, for stylers that don't make links.
    func link(_ text: String, to url: URL, fallback: String) -> String {
        return fallback
    }
}
