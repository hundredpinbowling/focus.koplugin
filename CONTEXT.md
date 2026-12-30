# Focus

A KOReader plugin that keeps a reader on the page by blocking everything except a few basic actions for a chosen length of time.

## Language

**Focus session**:
A period of a chosen number of minutes, measured in clock time from its start (including time asleep), during which only allowed actions work.
_Avoid_: Reading mode, reader mode, lock, timer

**Allowed action**:
An action that still works during a focus session. Anything not explicitly allowed is blocked.
_Avoid_: Basic feature, whitelisted action

**Blocked action**:
Any action that is not an allowed action; attempting one during a focus session has no effect beyond a brief reminder.
_Avoid_: Disabled feature

**Early exit**:
Ending a focus session before its time is up, made deliberately effortful by requiring the exit phrase.
_Avoid_: Cancel, unlock, quit

**Exit phrase**:
A randomly generated phrase the reader must type to make an early exit.
_Avoid_: Password, passcode, PIN

**Focus panel**:
The small window available only during a focus session, showing the time left and offering bookmarking, brightness and early exit.
_Avoid_: Menu, focus menu, toolbar
