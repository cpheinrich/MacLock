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

## Independent review

Independent review cleared the timer inputs and schedule editor after the delay validation and unit label fixes. All 72 tests passed after the fixes. The reviewer verified both modes and the editor in native previews.

```morpheus-review
{
  "version": 2,
  "base": "317ca0fe68734c0bfa6f0d4e4703e2a82f2e37a2",
  "reviewed": "12928af7421657a2e565c352e7142e841e511957",
  "covered": "4c063ff3443203f4949511164ffb2149b91a3086",
  "authorSession": "01a25303-454d-7a31-8117-9bda3169168b",
  "reviewerSession": "/root/app_review",
  "risk": "normal",
  "elapsedMinutes": 2.25,
  "timing": {
    "source": "clock",
    "durationMs": 135000,
    "evidence": "Parent UTC clock 2026-12-24 23:57:44 to 23:59:59 around /root/app_review."
  },
  "outcome": "complete",
  "summary": "Independent review cleared the timer inputs and schedule editor after the delay validation and unit label fixes. All 72 tests passed after the fixes. The reviewer verified both modes and the editor in native previews.",
  "contextRead": [
    "AGENTS.md",
    "hq/product/roadmap/ML-26-12-24-15.52.44-support-explicit-days-maclock.md",
    ".agent/decisions.md",
    ".agent/learned.md",
    ".agent/worklog/2026-12-09-improve-selected-app-blocks.md",
    ".agent/worklog/2026-12-24-multi-day-locks.md",
    "README.md"
  ],
  "findings": [
    {
      "id": "ML060-1",
      "severity": "substantive",
      "description": "A 59-second app delay could be persisted.",
      "paths": [
        "Sources/MacLockCore/AppBlockCoordinator.swift"
      ],
      "disposition": "fixed",
      "response": "Validate the chosen delay before persistence and separately require a future start at confirmation. Added regression tests at 59 and 60 seconds."
    },
    {
      "id": "ML060-2",
      "severity": "minor",
      "description": "Minutes wrapped across two lines in schedule editing.",
      "paths": [
        "Sources/MacLock/ContentView.swift"
      ],
      "disposition": "fixed",
      "response": "Use min and retain the full Minutes accessibility label."
    }
  ],
  "followUps": [
    {
      "reviewerSession": "/root/app_review",
      "commit": "4c063ff3443203f4949511164ffb2149b91a3086",
      "outcome": "cleared",
      "elapsedMinutes": 0.4,
      "timing": {
        "source": "clock",
        "durationMs": 24000,
        "evidence": "Parent UTC clock 2026-12-25 00:01:16 through 00:01:40 for /root/app_review."
      },
      "summary": "Verified identical trees after author normalization, selection and confirmation timing, regression assertions and three rendered layouts. Both findings cleared."
    }
  ]
}
```
