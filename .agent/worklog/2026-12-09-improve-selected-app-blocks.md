---
date: 2026-12-09
roadmap: ML-26-12-09-13.47.10
tags: [engineering]
---

# Improve selected-app blocks

The timer and the applications table are separate sections. The table is below the timer
before and during a block. Rows show application icons and keep deferred removals visible.
Both lock modes use the same delay heading.

An addition to a running block is persisted and enforced immediately, with the original
deadline. A removal updates future selections while the committed block retains the app.
Existing persisted bundle IDs remain authoritative on upgrade. An optional name dictionary
preserves labels for apps removed during a current lock. Edits before a scheduled block
starts keep the established future-selection behavior.

The full Swift suite passed 65 tests, including active additions, restart persistence,
deduplication, and exact start and end boundaries. Release tooling validated version 0.5.2.
The distribution runbook covers the reviewed build, anonymous verification and site update.
