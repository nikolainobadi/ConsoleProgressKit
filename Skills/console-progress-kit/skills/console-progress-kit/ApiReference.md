# ConsoleProgressKit API

Shows what a long-running Swift command is doing. `ProgressDisplay` and its two displays — `LiveProgressDisplay` for interactive terminals, `PlainProgressDisplay` for pipes, logs, and CI — plus how a running activity reports what it is doing (`ActivityHandle`), how notes are marked (`NoteStyle`), how to choose the live display's colors (`ProgressTheme`, `TerminalColor`), how to tell what a stream supports (`TerminalCapabilities`, `TerminalStream`, `TerminalSize`), and how to style a command's final output (`TextStyle`, `TextStyler`, `AnsiTextStyler`, `PlainTextStyler`).

## Contents

- Protocol: ProgressDisplay
- ProgressDisplay Implementations
- Class: LiveProgressDisplay
- Class: PlainProgressDisplay
- Struct: ActivityHandle
- Enum: NoteStyle
- Struct: ProgressTheme
- Enum: TerminalColor
- Enum: TerminalCapabilities
- Enum: TerminalStream
- Struct: TerminalSize
- Struct: TextStyle
- Protocol: TextStyler
- Struct: AnsiTextStyler
- Struct: PlainTextStyler
- Best Practices

---

<!-- type:ProgressDisplay -->
## Protocol: ProgressDisplay

Shows the user what a long-running command is doing. Progress is written to stderr so a command's results on stdout stay clean for pipes.

```swift
public protocol ProgressDisplay: Sendable
```

### Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `track<T>(_ title: String, operation: (ActivityHandle) async throws -> T) async throws -> T` | `T` | Shows `title` while `operation` runs, then marks it ✓ or ✗ with the elapsed time. Returns the operation's value; rethrows its error unchanged after the ✗ line is shown. |
| `note(_ text: String, style: NoteStyle)` | `Void` | Prints `text` as its own line, marked by `style`, above any activity that is still running. |
| `suspended<T>(_ body: () throws -> T) rethrows -> T` | `T` | Clears running activities from the screen while `body` runs, then redraws them. Wrap prompts and other user input. |
| `writeOutput(_ text: String)` | `Void` | Writes `text` and a newline to stdout without breaking up running activities. Use for a command's results. |
| `restoreTerminal()` | `Void` | Stops display output for good; the live display also erases running activities, resets colors, and shows the cursor. Later `track` operations and `suspended` bodies still execute, returning values or throwing errors, but the display writes nothing. |

### Usage Example

```swift
func makeDisplay() -> any ProgressDisplay {
    if TerminalCapabilities.standardErrorIsTerminal {
        return LiveProgressDisplay()
    }

    return PlainProgressDisplay()
}

let display = makeDisplay()
let summary = try await display.track("Building", operation: { activity in
    activity.update(detail: "compiling")
    return try await build()
})
display.writeOutput(summary)
```

### Shared Activity Timing

Both displays run `operation` the same way:

- The elapsed time comes from a `ContinuousClock` and is shown as seconds to one decimal place: `1.5s`, `42.0s`. There is no minutes form.
- The finished line is `✓ <title> (<elapsed>)` or `✗ <title> (<elapsed>)`. The activity's detail is never part of it.
- Any thrown error, including `CancellationError`, counts as a failure: the ✗ line is written first, then the same error is rethrown.
- The displays add no timeouts and throw nothing of their own.

```swift
do {
    try await display.track("Uploading", operation: { _ in try await upload() })
} catch {
    // "✗ Uploading (3.2s)" has already been printed; `error` is upload()'s own error
}
```

### ProgressDisplay Implementations

| Aspect | `LiveProgressDisplay` | `PlainProgressDisplay` |
|--------|-----------------------|------------------------|
| Meant for | Interactive terminals | Pipes, files, CI logs, non-interactive callers |
| Activity start | Spinner line in a region redrawn in place | `Title...` line |
| `update(detail:)` | Replaces `— detail` on the running line | New `Title — detail` line per non-nil detail; `nil` prints nothing |
| `markWaiting()` / `markRunning()` | Dim `◦ Title (waiting)` line while waiting; spinner returns when running | `Title — waiting` / `Title — started` lines |
| `output(line:)` | Last 5 lines dimmed under the activity; last 20 printed under ✗ on failure; dropped on success | Every line printed immediately, raw, no title prefix |
| `progress(completed:total:)` | 20-cell `█░` bar plus `c/t`, clamped (total of at least 1) | `Title — c/t`, raw numbers |
| `note(_:style:)` | Above the region, `!` in the theme's warning color for warnings; held while suspended | In order, uncolored |
| `suspended(_:)` | Erases the region, shows the cursor, holds finished lines and notes until resume | Just runs `body` |
| `writeOutput(_:)` | Erases the region on stderr, writes to stdout; region returns on the next tick | Writes to stdout |
| `restoreTerminal()` | Erases, shows cursor, writes `ESC[0m`, cancels timer, then silent forever | Silent forever |
| Colors and dimming | From its `ProgressTheme`, unless `supportsColor(on: .standardError)` is false | Never; takes no theme |
| Cursor and erase escape codes | Always written | Never |

Neither display picks itself. The caller chooses, usually with `TerminalCapabilities.standardErrorIsTerminal`.
<!-- /type:ProgressDisplay -->

<!-- type:LiveProgressDisplay -->
## Class: LiveProgressDisplay

Animates one spinner line per running activity on stderr, then replaces each with its outcome. Running activities share a region at the bottom of the output that is redrawn in place; finished ✓/✗ lines and notes print above it, so finished lines stack up in order while running ones stay below.

```swift
public final class LiveProgressDisplay: Sendable
extension LiveProgressDisplay: ProgressDisplay
```

### Initialization

| Initializer | Description |
|-------------|-------------|
| `init()` | Creates a display that uses `ProgressTheme.standard`, with nothing on screen. The redraw timer starts with the first activity. |
| `init(theme: ProgressTheme)` | Creates a display that uses `theme`'s colors for its whole lifetime. A theme can't be changed after creation or set per activity. Color support is read once, here: when `TerminalCapabilities.supportsColor(on: .standardError)` is false, the display draws without colors or dimming. |

### Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `track<T>(_ title: String, operation: (ActivityHandle) async throws -> T) async throws -> T` | `T` | Adds a spinner line for `title`, redraws immediately, and on finish prints the ✓/✗ line above the region. |
| `note(_ text: String, style: NoteStyle)` | `Void` | Prints the note above the region and redraws it. |
| `suspended<T>(_ body: () throws -> T) rethrows -> T` | `T` | Erases the region while `body` runs; resumes even if `body` throws. |
| `writeOutput(_ text: String)` | `Void` | Erases the region on stderr, then writes `text` to stdout. |
| `restoreTerminal()` | `Void` | Erases the region, shows the cursor, resets colors, and stops drawing for good. |

### Usage Example

```swift
let display = LiveProgressDisplay()

try await withThrowingTaskGroup(of: Void.self) { group in
    for task in tasks {
        group.addTask {
            try await display.track(task.title, operation: task.operation)
        }
    }
    try await group.waitForAll()
}
```

### Redraw Timing

- A timer on a private queue redraws the region every 80 ms, so spinners keep moving even while an activity blocks its thread on a synchronous call.
- The timer starts when the first activity starts and is cancelled when none remain.
- `ActivityHandle` updates only change state; the next tick draws them. A fast stream of updates costs no more than the frame rate.
- Ticks with nothing spinning and nothing changed draw nothing, so a display whose activities are all waiting goes quiet.
- All state is behind a `Mutex`, and text is written while it is held, so writes reach the terminal in the order the state changed.

### Fitting the Terminal

The size is read from stderr on every draw (`TerminalCapabilities.standardErrorSize`):

- Region lines longer than `max(width - 1, 1)` visible characters are cut to that limit, ending with `…` and a style reset. Escape codes don't count toward the width. Every character counts as one column, so emoji and other wide characters can still overflow.
- The region uses at most `max(height - 1, 1)` lines. When it is too tall, output tails are dropped first; if the titles still don't fit, the last activities collapse into a dim `… and N more` line.
- Notes and finished lines above the region are not cut.
- When the size can't be read (not a terminal), nothing is cut or collapsed.

### Line Formats

```
⠋ Build — compiling                         running, with detail
⠙ Upload ██████████░░░░░░░░░░ 2/4 — a.zip    running, with progress and detail
◦ Test (waiting)                            waiting (dim)
    error: missing symbol                   output tail (dim, indented 4 spaces)
✓ Build (12.4s)                             finished (✓ theme.success, ✗ theme.failure)
! Disk almost full                          warning note (! theme.warning)
```

The spinner frame uses `theme.spinner`, and the bar's filled `█` cells use `theme.progressBar`. Spinner frames cycle through `⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏`. The cursor is hidden while any activity is running and shown again when none are.

### Suspension and Stopping

- While suspended, the live region is not drawn; finished lines and notes are held and printed in order on resume. `writeOutput(_:)` still writes to stdout immediately.
- `suspended(_:)` is not meant to be nested: the inner call's resume ends the outer suspension.
- After `restoreTerminal()`, every method writes nothing, including `writeOutput`, and held lines are discarded. Activities still run, and `track` still returns their values or throws their errors.
<!-- /type:LiveProgressDisplay -->

<!-- type:PlainProgressDisplay -->
## Class: PlainProgressDisplay

Writes one line when an activity starts, one per update, and one when it finishes, with no animation or escape codes, for pipes, logs, and non-interactive callers.

```swift
public final class PlainProgressDisplay: Sendable
extension PlainProgressDisplay: ProgressDisplay
```

### Initialization

| Initializer | Description |
|-------------|-------------|
| `init()` | Creates a display. It keeps no state other than whether the terminal has been restored. |

### Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `track<T>(_ title: String, operation: (ActivityHandle) async throws -> T) async throws -> T` | `T` | Writes `Title...` to stderr, one line per update, then the uncolored ✓/✗ line. |
| `note(_ text: String, style: NoteStyle)` | `Void` | Writes the note to stderr: `text`, or `! text` for a warning. |
| `suspended<T>(_ body: () throws -> T) rethrows -> T` | `T` | Runs `body` and returns its result; there is nothing on screen to clear. |
| `writeOutput(_ text: String)` | `Void` | Writes `text` and a newline to stdout. |
| `restoreTerminal()` | `Void` | Stops all further writes. Writes no escape codes. |

### Usage Example

```swift
let display = PlainProgressDisplay()

try await display.track("Uploading release assets", operation: { activity in
    for (index, fileName) in fileNames.enumerated() {
        activity.progress(completed: index, total: fileNames.count)
        try await upload(fileName)
    }
    activity.progress(completed: fileNames.count, total: fileNames.count)
})
```

### Output Format

Everything except `writeOutput` goes to stderr:

```
Uploading release assets...
Uploading release assets — 0/3
Uploading release assets — 1/3
Uploading release assets — 2/3
Uploading release assets — 3/3
✓ Uploading release assets (1.8s)
```

- Concurrent activities interleave their lines; every line except raw `output(line:)` lines names its activity.
- Progress numbers are printed as given, with no clamping.
- Output lines are not replayed on failure, because they were already printed.
- After `restoreTerminal()`, nothing more is written, including `writeOutput`.
<!-- /type:PlainProgressDisplay -->

<!-- type:ActivityHandle -->
## Struct: ActivityHandle

Lets a running activity report what it is doing right now. A handle is passed to the `operation` closure of `ProgressDisplay.track(_:operation:)`; it has no public initializer.

```swift
public struct ActivityHandle: Sendable
```

### Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `update(detail: String?)` | `Void` | Shows `detail` after the activity's title, replacing any earlier detail; `nil` clears it. The detail is dropped from the finished ✓/✗ line. |
| `markWaiting()` | `Void` | Shows the activity as queued, such as while it waits for a free slot under a concurrency cap. |
| `markRunning()` | `Void` | Shows the activity as running again after `markWaiting()`. |
| `output(line: String)` | `Void` | Records one line of the activity's own output, such as a build log line. |
| `progress(completed: Int, total: Int)` | `Void` | Shows a progress bar for an activity made of a known number of steps. |

### Usage Example

```swift
try await display.track("Build and test", operation: { activity in
    for line in try await runBuild() {
        activity.output(line: line)
    }
})

try await display.track("Publishing 1.3.0", operation: { activity in
    for detail in ["pushing branch main", "creating tag 1.3.0", "pushing tag 1.3.0"] {
        activity.update(detail: detail)
        try await perform(detail)
    }
})
```

### How Each Display Shows Updates

| Method | Live display | Plain display |
|--------|--------------|---------------|
| `update(detail:)` | `⠋ Title — detail` on the running line | `Title — detail` line; `nil` prints nothing |
| `markWaiting()` | Dim `◦ Title (waiting)`, no spinner, no tail | `Title — waiting` |
| `markRunning()` | Spinner returns | `Title — started` |
| `output(line:)` | Last 5 shown dimmed and indented; last 20 printed under ✗ on failure | Printed immediately, raw |
| `progress(completed:total:)` | `Title ████░░… c/t`, clamped to `0...total`, total at least 1 | `Title — c/t`, unclamped |

- The live display draws updates on its next 80 ms tick, not immediately.
- The handle holds the display weakly; updates after the display is gone do nothing.
- Updates after `restoreTerminal()` do nothing.
- `markWaiting()` and `markRunning()` fit a concurrency limiter's wait and resume callbacks:

```swift
try await slots.run(onWait: activity.markWaiting, onResume: activity.markRunning, operation: { try await step() })
```
<!-- /type:ActivityHandle -->

<!-- type:NoteStyle -->
## Enum: NoteStyle

How a note is marked when it prints.

```swift
public enum NoteStyle: Sendable
```

### Cases

| Case | Associated Values | Description |
|------|-------------------|-------------|
| `info` | — | Printed as plain text. |
| `warning` | — | Prefixed with `!`. The live display colors it with its theme's `warning` color; the plain display leaves it uncolored. |

### Usage Example

```swift
display.note("Using cached results.", style: .info)
display.note("Disk almost full.", style: .warning)
```
<!-- /type:NoteStyle -->

<!-- type:ProgressTheme -->
## Struct: ProgressTheme

Requires ConsoleProgressKit `0.7.0` or later, including `LiveProgressDisplay(theme:)`.

The colors `LiveProgressDisplay` uses for its spinner, progress bar, and status symbols.

```swift
public struct ProgressTheme: Sendable
```

### Initialization

| Initializer | Description |
|-------------|-------------|
| `init(spinner: TerminalColor?, progressBar: TerminalColor?, success: TerminalColor, failure: TerminalColor, warning: TerminalColor)` | Creates a theme. Every color is required; pass `nil` for `spinner` or `progressBar` to use the terminal's default foreground color. |

### Properties

| Property | Type | Description |
|----------|------|-------------|
| `spinner` | `TerminalColor?` | The color of the spinner frame. `nil` uses the default foreground color. |
| `progressBar` | `TerminalColor?` | The color of the bar's filled cells. `nil` uses the default foreground color; it doesn't take the spinner's color. |
| `success` | `TerminalColor` | The color of the `✓` on a succeeded activity. |
| `failure` | `TerminalColor` | The color of the `✗` on a failed activity. |
| `warning` | `TerminalColor` | The color of the `!` on a warning note. |
| `standard` | `ProgressTheme` | Static. No spinner or bar color, green success, red failure, yellow warning. `LiveProgressDisplay()` uses it. |

### Usage Example

```swift
let theme = ProgressTheme(spinner: .cyan, progressBar: .brightBlue, success: .green, failure: .red, warning: .yellow)
let display = LiveProgressDisplay(theme: theme)
```

### What a Theme Doesn't Color

- Titles, detail text, info notes, the bar's empty cells, and its `c/t` count stay in the default foreground color.
- Waiting lines, output tails, and `… and N more` stay dim.

### When a Theme Is Ignored

From `0.8.0`, a theme applies only when `TerminalCapabilities.supportsColor(on: .standardError)` is true. Under `NO_COLOR`, `TERM=dumb`, or a redirected stderr, the live display draws no colors and no dimming, even with an explicit theme.
<!-- /type:ProgressTheme -->

<!-- type:TerminalColor -->
## Enum: TerminalColor

Requires ConsoleProgressKit `0.7.0` or later.

One of the 16 named ANSI colors. The exact shade of each color comes from the user's terminal palette.

```swift
public enum TerminalColor: Sendable
```

### Cases

| Standard | Bright |
|----------|--------|
| `black` | `brightBlack` |
| `red` | `brightRed` |
| `green` | `brightGreen` |
| `yellow` | `brightYellow` |
| `blue` | `brightBlue` |
| `magenta` | `brightMagenta` |
| `cyan` | `brightCyan` |
| `white` | `brightWhite` |
<!-- /type:TerminalColor -->

<!-- type:TerminalCapabilities -->
## Enum: TerminalCapabilities

A caseless namespace for what the attached terminal supports.

```swift
public enum TerminalCapabilities
```

### Methods

`supportsColor(on:)` and `textStyler(for:)` require ConsoleProgressKit `0.8.0` or later; `size(for:)` requires `0.9.0` or later.

| Method | Returns | Description |
|--------|---------|-------------|
| `supportsColor(on stream: TerminalStream)` | `Bool` | Static. True only when `stream` is a terminal, `NO_COLOR` is unset or empty, and `TERM` isn't `dumb`. The answer covers all styling, so bold, dim, and underline are off whenever color is. |
| `textStyler(for stream: TerminalStream)` | `any TextStyler` | Static. `AnsiTextStyler` when `supportsColor(on: stream)` is true, otherwise `PlainTextStyler`. |
| `size(for stream: TerminalStream)` | `TerminalSize?` | Static. The size of the terminal `stream` is attached to, or `nil` when it can't be read. 0.9.0 or later. |

### Properties

| Property | Type | Description |
|----------|------|-------------|
| `standardErrorIsTerminal` | `Bool` | Whether stderr is attached to a terminal, rather than a pipe or a file. Static. |
| `standardErrorSize` | `TerminalSize?` | The size of the terminal stderr is attached to, or `nil` when it can't be read. The same as `size(for: .standardError)`. Static. |

### Usage Example

```swift
func makeDisplay() -> any ProgressDisplay {
    if TerminalCapabilities.standardErrorIsTerminal {
        return LiveProgressDisplay()
    }

    return PlainProgressDisplay()
}
```

### Behavior

- `standardErrorIsTerminal` is `isatty(STDERR_FILENO) == 1`, read fresh on each access.
- `size(for:)` asks the terminal with `ioctl(TIOCGWINSZ)` on the stream's file descriptor on each call, and is `nil` when the stream isn't a terminal, the call fails, or the terminal reports zero columns or rows. `standardErrorSize` is the same as `size(for: .standardError)`.
- To fit a command's final output to the screen, use `size(for: .standardOutput)`, not `standardErrorSize`: stdout can be piped (`tool | less`) while stderr is still a terminal.
- Neither display picks itself; the caller chooses live or plain. `LiveProgressDisplay` checks `supportsColor(on: .standardError)` once when it is created, to decide whether to draw colors and dimming, and reads `standardErrorSize` on every draw to fit its region.
- No API reports a dumb terminal. `TERM=dumb` turns color off, but the live display still writes cursor codes, so callers who need to support one should check `TERM` themselves and use `PlainProgressDisplay`.
<!-- /type:TerminalCapabilities -->

<!-- type:TerminalStream -->
## Enum: TerminalStream

Requires ConsoleProgressKit `0.8.0` or later.

A standard stream to ask terminal questions about. Progress and results can be redirected separately, so the answer depends on the stream.

```swift
public enum TerminalStream: Sendable
```

### Cases

| Case | Associated Values | Description |
|------|-------------------|-------------|
| `standardOutput` | — | Where a command's results go. |
| `standardError` | — | Where progress and notes go. |
<!-- /type:TerminalStream -->

<!-- type:TerminalSize -->
## Struct: TerminalSize

The width and height of a terminal, in columns and rows.

```swift
public struct TerminalSize: Sendable
```

### Properties

| Property | Type | Description |
|----------|------|-------------|
| `width` | `Int` | Number of columns. |
| `height` | `Int` | Number of rows. |

### Usage Example

```swift
if let size = TerminalCapabilities.size(for: .standardOutput) {
    let separator = String(repeating: "─", count: size.width)
}
```

Its initializer is not public; values come from `TerminalCapabilities.size(for:)` (0.9.0+) and `TerminalCapabilities.standardErrorSize`.
<!-- /type:TerminalSize -->

<!-- type:TextStyle -->
## Struct: TextStyle

Requires ConsoleProgressKit `0.8.0` or later.

How a piece of text looks.

```swift
public struct TextStyle: Sendable, Equatable
```

### Initialization

| Initializer | Description |
|-------------|-------------|
| `init(name: String, color: TerminalColor?, isBold: Bool, isDim: Bool, isUnderlined: Bool)` | Creates a style. `name` identifies it in `TaggingTextStyler` output, so give each style a distinct name. |

### Standard Styles

Static properties.

| Style | Look |
|-------|------|
| `title` | bold cyan |
| `heading` | bold |
| `added` | green |
| `deleted` | red |
| `muted` | dim |
| `standout` | bold magenta |
| `success` | bold green |
| `warning` | bold yellow |
| `failure` | bold red |
| `command` | bold |
| `url` | underline |

### Usage Example

```swift
extension TextStyle {
    static let ticketID = TextStyle(name: "ticketID", color: .yellow, isBold: false, isDim: false, isUnderlined: false)
}

let styler = TerminalCapabilities.textStyler(for: .standardOutput)
display.writeOutput(styler.styled("PROJ-42", as: .ticketID))
```
<!-- /type:TextStyle -->

<!-- type:TextStyler -->
## Protocol: TextStyler

Requires ConsoleProgressKit `0.8.0` or later.

A type that applies a `TextStyle` to text and makes clickable links. `link(_:to:fallback:)` requires `0.10.0` or later.

```swift
public protocol TextStyler: Sendable
```

### Methods

| Method | Returns | Description |
|--------|---------|-------------|
| `styled(_ text: String, as style: TextStyle)` | `String` | Returns `text` in `style`. |
| `link(_ text: String, to url: URL, fallback: String)` | `String` | Returns `text` as a clickable link to `url`, or `fallback` when the styler doesn't make links. Has a default that returns `fallback`, so a custom styler only has to implement `styled(_:as:)`. 0.10.0 or later. |
| `successLine(_ text: String)` | `String` | Extension. `✅`, a space, and `text` in `.success`. |
| `warningLine(_ text: String)` | `String` | Extension. `⚠️`, a space, and `text` in `.warning`. |
| `failureLine(_ text: String)` | `String` | Extension. `❌`, a space, and `text` in `.failure`. |

### Styles Don't Nest

Every span ends with a full reset, so text after an inner span loses the outer style, and the inner span picks up any outer bold. Style adjacent pieces separately and join the results. Nesting isn't detected at runtime.

```swift
let line = styler.styled("Ticket ", as: .heading) + styler.styled("PROJ-42", as: .standout)
```

### Links

Requires ConsoleProgressKit `0.10.0` or later.

Choose the styler for the destination stream. Use `textStyler(for: .standardOutput)` with `writeOutput(_:)` and `textStyler(for: .standardError)` with `note(_:style:)`. The two streams can be redirected independently.

```swift
import Foundation
import ConsoleProgressKit

func writeBuildResultsLink(path: String, display: any ProgressDisplay) {
    let folder = URL(filePath: path, directoryHint: .isDirectory)
    let styler = TerminalCapabilities.textStyler(for: .standardOutput)
    let linkText = styler.styled("Open the build results", as: .url)

    display.writeOutput(styler.link(linkText, to: folder, fallback: path))
}
```

| Styler | Result of `link(_:to:fallback:)` |
|--------|----------------------------------|
| `AnsiTextStyler` | `text` inside the OSC 8 escape sequences that open and close a link to `url.absoluteString`. Empty `text` is returned unchanged. |
| `PlainTextStyler` | `fallback` |
| `TaggingTextStyler` (tests) | `<link to="address">text</link>` |
| A custom styler without its own `link` | `fallback` |

- `text` is used exactly as passed and may already be styled, although styles don't nest. The method adds no style of its own.
- `NO_COLOR` (non-empty), `TERM=dumb`, and output that isn't a terminal turn links off with all other styling, because `textStyler(for:)` then returns `PlainTextStyler`.
- `textStyler(for:)` selects a styler based on color support. A terminal can display ANSI colors and still show a link as just its label, so choose text that makes sense by itself.
- Use links in final output and notes, not in an activity's title or detail, where a line that's too long for the terminal could be cut inside the link.
<!-- /type:TextStyler -->

<!-- type:AnsiTextStyler -->
## Struct: AnsiTextStyler

Requires ConsoleProgressKit `0.8.0` or later.

Wraps text in one escape sequence and a reset, whatever the output stream supports. Codes are joined with `;` in a fixed order: bold, dim, underline, color. Empty text, and text in a style with no attributes, is returned unchanged. From `0.10.0`, `link(_:to:fallback:)` makes a clickable link and ignores `fallback`. Prefer `TerminalCapabilities.textStyler(for:)`, which respects the user's terminal and settings.

```swift
public struct AnsiTextStyler: TextStyler
```

| Initializer | Description |
|-------------|-------------|
| `init()` | Creates a styler. |
<!-- /type:AnsiTextStyler -->

<!-- type:PlainTextStyler -->
## Struct: PlainTextStyler

Requires ConsoleProgressKit `0.8.0` or later.

Returns text unchanged. From `0.10.0`, `link(_:to:fallback:)` returns `fallback`.

```swift
public struct PlainTextStyler: TextStyler
```

| Initializer | Description |
|-------------|-------------|
| `init()` | Creates a styler. |
<!-- /type:PlainTextStyler -->

---

## Best Practices

- **Depend on `any ProgressDisplay`** — Pass the protocol into the code that does the work, and construct `LiveProgressDisplay` or `PlainProgressDisplay` once, at the entry point.
- **Choose the display from the terminal** — Use `LiveProgressDisplay` only when `TerminalCapabilities.standardErrorIsTerminal` is true (and the session is interactive); otherwise use `PlainProgressDisplay`. The live display drops colors when stderr isn't a terminal, but it still writes cursor and erase codes, even into a file.
- **Choose colors when creating the live display** — Pass a `ProgressTheme` to `LiveProgressDisplay(theme:)`. `ProgressDisplay` has no color API, so code that takes `any ProgressDisplay` doesn't need to change, and `PlainProgressDisplay` and `MockProgressDisplay` take no theme.
- **Choose the styler for the stream the text goes to** — `textStyler(for: .standardOutput)` for `writeOutput(_:)` and `textStyler(for: .standardError)` for `note(_:style:)`; the two can differ when one is redirected.
- **Put links only in final output and notes** — Use `link(_:to:fallback:)` (0.10.0+) with `writeOutput(_:)` and `note(_:style:)`, never in an activity's title or detail. Choose link text that makes sense by itself, and pass the plain address or path as `fallback` for when `NO_COLOR` or a redirected stream turns links off.
- **Read the size of the stream the text goes to** — `size(for: .standardOutput)` to fit `writeOutput(_:)` text and `size(for: .standardError)` for progress and notes; stdout is `nil` when piped even when stderr is a terminal.
- **Write results with `writeOutput(_:)`, not `print`** — `print` writes over the live region; `writeOutput` erases it first and keeps progress on stderr and results on stdout.
- **Wrap every prompt in `suspended(_:)`** — Otherwise the live region is redrawn over the prompt. It costs nothing with the plain display.
- **Call `restoreTerminal()` on early exit** — Register it as a Ctrl-C cleanup so the cursor is shown and colors are reset. A normal finish restores the cursor on its own.
- **Expect the error after the ✗ line** — `track` prints the failure, then rethrows the operation's error unchanged; don't print the failure again.
- **Don't rely on output after restoring** — Once `restoreTerminal()` runs, both displays drop everything, including `writeOutput`.
- **Only report through the handle you were given** — `ActivityHandle` has no public initializer; keep it inside the `operation` closure, or pass it down to the functions that do the work.
- **Test with `MockProgressDisplay`** — In tests, inject the mock from the `ConsoleProgressTesting` product instead of a silenced real display; see `TestingReference.md`.
- **Use `update(detail:)` for "what's happening now", `output(line:)` for logs** — Details replace each other and vanish from the finished line; output lines are kept so a failure shows them.
- **Report progress with the final count** — Call `progress(completed: total, total: total)` at the end, or the live bar stops one step short.
- **Pair `markWaiting()` with `markRunning()`** — In the live display, a waiting activity hides its spinner, detail, progress, and output tail until it is marked running again. The plain display continues printing updates while waiting.
- **Check `standardErrorIsTerminal`, not stdout** — Progress is drawn on stderr, so stdout being piped doesn't mean the live display is wrong.
- **Expect `size(for:)` and `standardErrorSize` to be `nil` in CI** — They need a real terminal; code that uses them must handle `nil`.
