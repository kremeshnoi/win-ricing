# 0007. Slot arrows can be turned off

- Status: accepted
- Date: 2026-11-23

## Context

[ADR 0006](0006-comm-slots-on-bare-arrows.md) gave bare `left` and `right` on `12-eve`, `4-browser` and `10-comm` to the slot daemons. Some of the time the app needs those arrows: a text field, a chat box, a page.

## Decision

`lwin+up` turns the slot arrows on, `lwin+down` turns them off, on any workspace. The state is the named manual-reset event `GlazeWmSlotKeys`, set when on; `index.ahk` checks it before taking `left` and `right`. After a change `index.ahk` releases `GlazeWmEveRedraw`, `GlazeWmZenRedraw` and `GlazeWmCommRedraw`, and each daemon redraws its slots: all numbers turn dim while the arrows are off.

## Consequences

- With the arrows off `left` and `right` reach the app on every workspace; the slots stay, only the keys change.
- The state lives as long as `index.ahk` or a daemon holds the event; a restart of all of them turns the arrows on again.
- `lwin+up` and `lwin+down` no longer maximize or minimize a window; GlazeWM does not use them.
- A daemon and an `index.ahk` from before this change do not talk to each other: deploy and restart them together.
