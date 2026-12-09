---
date: 2026-12-09
roadmap: ML-26-12-09-14.05.27
tags: [engineering, devops]
---

# Clarify MacLock mode controls and local releases

MacLock displays its existing app icon next to the title at 34 points. The native mode picker
shows both segment icons and names. The timing panels have no duplicate mode labels, and the
blocked applications table uses a 24-point heading below the timer.

GitHub Actions verifies the reviewed release source. The checked-in runbook documents local
Developer ID signing, Keychain-backed notarization, anonymous artifact verification, and
the website update. Release credentials and device-specific details stay on the release Mac.
The candidate release version is 0.5.3, build 14.

All 65 Swift tests, the release tooling checks, and Actionlint passed. A native preview used the
bundled app icon and fake lock services. It showed Entire Mac, idle Selected apps, and active
Selected apps, and exercised the control action and automatic mode selection.

## Independent review

Independent review cleared the picker, title and table heading after inspecting the three native previews and checking accessibility selection. The reviewer also verified the local-signing runbook, read-only release preflight, version and release tooling.

```morpheus-review
{
  "version": 2,
  "base": "a1e736ffc987e345be11a8e89e7f0e459009e172",
  "reviewed": "304accc6cea3101e7c8e4b99a2b54791efd8c5c3",
  "covered": "304accc6cea3101e7c8e4b99a2b54791efd8c5c3",
  "authorSession": "01a25c54-b544-71c2-9bfd-a7c3d95bb128",
  "reviewerSession": "/root/app_053_reviewer",
  "risk": "normal",
  "elapsedMinutes": 0.8286,
  "timing": {
    "source": "clock",
    "durationMs": 49716,
    "evidence": "UTC session log timestamps the review invocation at 22:08:05.456 and its verdict at 22:08:55.172 on 2026-12-09."
  },
  "outcome": "complete",
  "summary": "Independent review cleared the picker, title and table heading after inspecting the three native previews and checking accessibility selection. The reviewer also verified the local-signing runbook, read-only release preflight, version and release tooling.",
  "contextRead": [
    "AGENTS.md",
    ".agent/decisions.md",
    ".agent/learned.md",
    "README.md",
    "docs/distribution.md",
    "hq/product/roadmap/ML-26-12-09-13.47.10-improve-selected-app-blocks.md",
    "hq/product/roadmap/ML-26-12-09-14.05.27-clarify-modes-local-release.md",
    ".agent/worklog/2026-12-09-improve-selected-app-blocks.md",
    ".agent/worklog/2026-12-09-clarify-modes-local-release.md"
  ],
  "findings": []
}
```
