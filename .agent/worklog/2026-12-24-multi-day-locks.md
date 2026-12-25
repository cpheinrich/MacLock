---
date: 2026-12-24
roadmap: ML-26-12-24-15.52.44
tags: [engineering]
---

# Multi-day locks and delayed starts

Mac and selected-app timers now show Days, Hours and Minutes. All three values are
required, with Days initially zero. An empty component could otherwise change a
lock or a start time without the user intending it. Presets reset all components.
Schedule edits capture all three units so an unchanged delay retains its exact start.

Both duration and delay are capped independently at 30 elapsed days. The former
24 hours and zero minutes input remains valid. The SSH command format and stored
absolute dates are unchanged. Older remote installations still have their original
one-day limit. The Tor timer keeps its own policy.

## Verification

The debug build and 32 focused tests passed. The complete suite passed all 71 tests.
Tests cover empty fields, extreme inputs, preset and edit round trips, the old 24-hour
input, both limits and remote and selected-app schedules. Release tool tests, version
verification for 0.6.0, plist lint and roadmap validation passed. No live lock was started.
