# Focus

A KOReader plugin that keeps you on the page for a chosen number of minutes. See `CONTEXT.md` for the terms used and `docs/adr/` for design decisions. Needs KOReader v2026.07.1 or newer.

## Use

Copy `focus.koplugin` into KOReader's `plugins` folder (on a Kobo, `.adds/koreader/plugins`) and restart KOReader. With a book open, choose **Focus session** in the tools menu, or assign **Start focus session** to a gesture.

During a session, tap the top of the screen for the time left, bookmarking, brightness and ending early. Restarting KOReader always clears a session.

## Tests

    test/run                  # against the minimum supported release
    test/run --nightly        # against the latest nightly
    test/run blocking pinch   # one spec file, tests whose name contains "pinch"

The tests drive a real KOReader without a visible window. The first run downloads it into `.koreader/`, separate from any other installation. Needs x86_64 Linux. `KEEP=1` keeps each test's logs and settings; `KO_DEBUG=1` makes the logs verbose.

## Checklist on a Clara HD

Update KOReader first if it is older than v2026.07.1.

- [x] Sleep and wake during a session: still blocked, and the time left has gone down
- [x] Sleep past the end: the session has ended and nothing is blocked
- [x] Brightness, warmth and light on/off work from the focus panel and by gesture
- [x] Tapping the top of the screen opens the focus panel reliably
- [x] The exit phrase can be typed without frustration
- [x] The reminder is readable, including after a long-press
- [x] Restarting KOReader during a session clears it

## License

[GNU Affero General Public License v3.0](LICENSE), the same as KOReader.
