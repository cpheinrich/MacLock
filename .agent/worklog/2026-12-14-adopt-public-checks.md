---
date: 2026-12-14
roadmap: ML-26-12-14-22.12.43
tags: [engineering, devops]
---

MacLock uses the public shared project checks and release preflight. Signing and
notarization stay local. The release tooling test verifies all four workflow
references. No application code, downloads or release credentials changed.

The reviewer verified all four calls against morpheus-workflows at 60595ae, including the event triggers, permissions, protected check names and read-only release preflight. Signing and notarization stay local. Actionlint and release tooling tests passed independently. No findings.

```morpheus-review
{
  "version": 2,
  "base": "a667199195cc751fa365e80087c35d3d87abad68",
  "reviewed": "972e7adb57b89fc3d912b3e296b211030aed1497",
  "covered": "972e7adb57b89fc3d912b3e296b211030aed1497",
  "authorSession": "01a27823-6954-7dc3-a478-eb88b9bbaa42",
  "reviewerSession": "/root/review_maclock",
  "risk": "normal",
  "elapsedMinutes": 1.7333333333333334,
  "timing": {
    "source": "clock",
    "durationMs": 104000,
    "evidence": "/root/review_maclock initial review, date -u +%s start 1797315315 and finish 1797315419."
  },
  "outcome": "complete",
  "summary": "The reviewer verified all four calls against morpheus-workflows at 60595ae, including the event triggers, permissions, protected check names and read-only release preflight. Signing and notarization stay local. Actionlint and release tooling tests passed independently. No findings.",
  "contextRead": [
    "AGENTS.md",
    "morpheus.json",
    ".agent/decisions.md",
    ".agent/learned.md",
    "docs/distribution.md",
    "hq/product/roadmap/ML-26-12-14-22.12.43-adopt-public-checks.md",
    "hq/product/roadmap/ML-26-12-09-14.05.27-clarify-modes-local-release.md",
    ".agent/worklog/2026-12-14-adopt-public-checks.md"
  ],
  "findings": []
}
```
