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

## Independent review

Independent review cleared the Swift changes and runbook after verifying the mixed-state table, the picker warning, and the focused coordinator tests.

```morpheus-review
{
  "version": 2,
  "base": "6e595c713470ebdc2d538ae0e24ff80f21451794",
  "reviewed": "ef809ced189d0c20461a14932ce0df418fd79289",
  "covered": "10d0f176ed9b40aecea12fb1018ea2691d957beb",
  "authorSession": "01a25c54-b544-71c2-9bfd-a7c3d95bb128",
  "reviewerSession": "/root/app_052_reviewer",
  "risk": "normal",
  "elapsedMinutes": 1.1662833333333333,
  "timing": {
    "source": "clock",
    "durationMs": 69977,
    "evidence": "The UTC session log timestamps the review invocation at 21:50:33.241 and the verdict at 21:51:43.218 on 2026-12-09."
  },
  "outcome": "complete",
  "summary": "Independent review cleared the Swift changes and runbook after verifying the mixed-state table, the picker warning, and the focused coordinator tests.",
  "contextRead": [
    "AGENTS.md",
    ".agent/decisions.md",
    ".agent/learned.md",
    "README.md",
    "docs/distribution.md",
    "hq/product/roadmap/ML-26-12-09-13.47.10-improve-selected-app-blocks.md",
    "hq/product/roadmap/ML-26-12-09-12.01.44-initialize-public-team.md",
    ".agent/worklog/2026-12-09-improve-selected-app-blocks.md",
    ".agent/worklog/2026-12-09-initialize-public-team.md"
  ],
  "findings": [
    {
      "id": "ML052-1",
      "severity": "substantive",
      "description": "Apps saved while waiting for a schedule were visually indistinguishable from committed apps, and picking them after the start did not join the block.",
      "paths": [
        "Sources/MacLock/BlockedApplicationsView.swift",
        "Sources/MacLockCore/AppBlockCoordinator.swift",
        "Tests/MacLockCoreTests/AppBlockCoordinatorTests.swift",
        "README.md"
      ],
      "disposition": "fixed",
      "response": "Label future-only apps. Picking a saved app after the start enforces the current block with the same deadline and keeps one saved row."
    },
    {
      "id": "ML052-2",
      "severity": "substantive",
      "description": "A scheduled block could start while the picker was open and immediately close an app without the warning visible on the active screen.",
      "paths": [
        "Sources/MacLock/ContentView.swift"
      ],
      "disposition": "fixed",
      "response": "Show the warning inside the system app picker before the user confirms."
    },
    {
      "id": "ML052-3",
      "severity": "minor",
      "description": "The runbook omitted the Gatekeeper arguments needed to assess disk images.",
      "paths": [
        "docs/distribution.md"
      ],
      "disposition": "fixed",
      "response": "Use the release builder's disk-image assessment command."
    }
  ],
  "followUps": [
    {
      "reviewerSession": "/root/app_052_reviewer",
      "commit": "10d0f176ed9b40aecea12fb1018ea2691d957beb",
      "outcome": "cleared",
      "elapsedMinutes": 0.17743333333333333,
      "timing": {
        "source": "clock",
        "durationMs": 10646,
        "evidence": "The UTC session log timestamps the follow-up at 21:52:19.061 and the verdict at 21:52:29.707 on 2026-12-09."
      },
      "summary": "All findings resolved. Verified the mixed-state preview, picker text, exact assessment command, and nine passing AppBlockCoordinator tests."
    }
  ]
}
```
