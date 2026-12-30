# Block input with an allowed list instead of hiding menu items

During a focus session we block all touch input except a list of allowed actions, held only in memory. We considered hiding menu items by rewriting KOReader's menu-order files, as [Menu Customizer](https://github.com/JoeBumm/Koreader-Menu-customizer) does. We rejected it because most distractions (long-press for definitions and highlights, pinch to resize, the bottom panel, swipe gestures) never go through the top menu, and because a crash mid-session would leave the reader's saved menus stripped.

## Consequences

- New KOReader features and other plugins' gestures are blocked by default, without the plugin having to know about them.
- Restarting KOReader always clears a focus session. This is a deliberate way out if the plugin misbehaves, accepted even though it bypasses the exit phrase.
- We depend on KOReader's internal input handling, which may change between releases. The minimum supported code is v2026.07.1 (the same commit as v2026.07.2).
- KOReader's own "Disable touch input" is not sufficient as is: it switches itself off when the device wakes and whenever a popup appears.
