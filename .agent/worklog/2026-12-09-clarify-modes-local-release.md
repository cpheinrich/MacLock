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
