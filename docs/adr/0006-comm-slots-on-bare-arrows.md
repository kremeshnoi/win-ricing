# 0006. Messengers share one slotted workspace; slots switch on bare arrows

- Status: accepted
- Date: 2026-11-22

## Context

Telegram and Discord had a workspace each, Signal and WhatsApp none. Four messengers tiled on one workspace get narrow, the same problem Zen had before [ADR 0005](0005-zen-slots.md). `ctrl+left` and `ctrl+right` to switch slots felt like one key too many.

## Decision

`10-comm` holds Telegram, Discord, Signal and WhatsApp, on `ctrl+shift+m`; `ctrl+shift+x` is free. `comm.ps1` is a copy of `zen.ps1` for their main windows, with its own events, slots file and logon entry `Run\GlazeWM Comm`. On `12-eve`, `4-browser` and `10-comm` `index.ahk` sends bare `left` and `right` to the slot daemon; `ctrl+left` and `ctrl+right` reach the app again.

GlazeWM reports the WhatsApp process as `WhatsApp`, not `WhatsApp.Root`, so the rules match both.

## Consequences

- On those three workspaces bare `left` and `right` never reach the app: no cursor moves in a text field, a chat box or EVE. `ctrl+left`, `ctrl+right` and `shift+left`, `shift+right` still work.
- WhatsApp closed to the tray has a hidden window that GlazeWM does not manage; it lands on `10-comm` when opened again.
- A fix to the slot logic goes into all three scripts.
- A key press releases a named semaphore instead of setting an event, so quick presses are counted, not merged; the daemon steps from the slots it already knows and handles presses before GlazeWM events. A daemon and an `index.ahk` from before this change do not talk to each other: deploy and restart them together.
- YASB shows one `slots` widget that reads the three slot files every 100 ms.
- Supersedes the key choice of [ADR 0005](0005-zen-slots.md); the slots themselves stay.
