# MacLock

MacLock is a small, local macOS utility for creating fixed-duration boundaries. Its timer can lock
the Mac while background work continues.

Closing a MacBook lid still invokes macOS clamshell sleep; MacLock prevents idle system sleep while
the machine remains open.

## How it works

MacLock is a self-boundary, not a security boundary. It is designed to make an impulsive return to
the computer inconvenient. Safe Mode, another administrator account, revoked Accessibility access,
or deliberate system modification can bypass it.

The published version:

- defaults to 15 minutes and offers 15-minute, 30-minute, 1-hour, 2-hour, 4-hour, 8-hour, and
  12-hour Mac-lock presets;
- can schedule the Mac lock to begin after a chosen delay of 1 minute to 30 days; a schedule can
  be edited or cancelled only while its start is more than 30 minutes away, so delays of 30
  minutes or less become fixed as soon as they are confirmed;
- accepts custom Mac durations up to 30 days;
- stores an absolute deadline and resumes an active lock after the app relaunches;
- stores an absolute Mac-lock start time for delayed locks and resumes the schedule after relaunch;
- registers a launchd-managed guardian that relaunches MacLock while its deadline is active;
- permits logout, restart, and shutdown by suspending guardian relaunches when the user session resigns;
- attempts to register its guardian without blocking a timer when macOS rejects registration;
- keeps the Mac awake with an IOKit power assertion while allowing the display to turn off;
- uses the standard Control-Command-Q Lock Screen command through a Core Graphics keyboard event.
- controls selected Macs over SSH using a bundled command while each Mac keeps its own enforcement;
- stores editable remote device names, Tailscale SSH hosts, and macOS usernames on the controlling Mac;
- starts with only This Mac selected for a Mac lock.
- lets you save a list of selected apps, then block those apps for 1 minute to 30 days
  now or after a delay of up to 30 days, while the rest of the Mac remains usable;
- keeps selected-app blocks across relaunches, immediately applies an active block to newly
  added apps, and defers removing a blocked app until the timer ends.

## Setting a timer

Enter days, hours and minutes for the duration and, if scheduling, for the delay.
Days starts at zero. Enter a zero for each unused unit. A blank field or an all-zero
interval keeps its action disabled. A day means 24 elapsed hours, including across
daylight saving changes. Each interval can be up to 30 days. Check the dates and
times in the confirmation before committing. Update remote Macs to 0.6.0 or later
before sending a duration or delay longer than 24 hours.

Quitting or Force Quitting MacLock during an active deadline causes its launchd guardian to relaunch
it and resume enforcement. Safe Mode, another administrator account, disabling the background item,
or deliberate system modification remain possible bypasses. This is deliberate deterrence, not
tamper-proof access control.

## Install

The recommended install is the notarized DMG attached to each
[GitHub Release](https://github.com/cpheinrich/MacLock/releases). Download the DMG, open it, and
drag MacLock to Applications. Release artifacts are kept out of Git history so each version has one
immutable source commit, checksum, and downloadable binary.

For development on a Mac with an Apple signing certificate:

```sh
make test
make install
open /Applications/MacLock.app
```

On first use of the Mac-lock timer, select **Grant Access** and approve MacLock under **System
Settings → Privacy & Security → Accessibility**.
Also allow MacLock under **System Settings → General → Login Items & Extensions** if macOS asks;
the background guardian is what restores an active lock after Quit or Force Quit.
Choose a duration and confirm **Lock Mac Now**.
For a delayed Mac lock, choose its duration and the delay under **Or lock after a delay**, then confirm
**Schedule Mac Lock**. The confirmation shows the exact start and end times. Before the edit cutoff,
the scheduled card offers **Edit schedule** and **Cancel schedule**. Once the start is 30 minutes
away, those controls disappear and the lock begins automatically at the selected time.

For an app-only boundary, choose **Selected apps** in the mode picker. Add one or
more installed apps, choose a duration, then block them now or schedule a later start.
MacLock matches their bundle identifiers, closes already running matches, and checks
for newly opened matches during the window. Save work in those apps first: closing them
may discard unsaved changes. A newly opened app may appear briefly before it closes.
If macOS keeps an app running after repeated close attempts, MacLock shows a warning
and continues trying until the deadline.
The **Blocked applications** table stays below the timer. During an active block, adding an app
closes it immediately and keeps it blocked until the same deadline. Removing an app takes it out
of future blocks. The table keeps it visible until the committed block ends. Edits while waiting
for a scheduled block apply to future blocks. Once the block starts, choose the app again to
apply the running lock. You can cancel a scheduled block before it starts. App blocking is
available in the notarized direct-download build.

If you accidentally start a block, follow the recovery FAQ at
[mor.llc/apps/maclock](https://mor.llc/apps/maclock): boot in Safe Mode, then clear
the MacLock preferences domain. This resets all saved MacLock settings.

## Multiple Macs

Install the same MacLock release on every Mac and grant Accessibility and Login Item permission on
each account that will enforce a Mac lock. On the controlling Mac, open **Devices…** and add the
other Macs' names, Tailscale hostnames, and SSH usernames. The **Test** button checks that the
installed MacLock answers in that account without starting a lock. SSH must use a trusted host key
and a key that works without a password prompt; MacLock uses your existing `~/.ssh/config` for key
selection. Remote Macs must have a signed-in graphical user session when a new lock is sent.

The Mac confirmation defaults to This Mac only. Change the checkboxes for a particular action as
needed. MacLock sends identical
absolute start and end times to remote Macs, reports each result, and applies a selected local lock
last. A remote lock continues independently if the Tailscale or SSH connection later drops. An
unreachable Mac is reported as a failure; no lock is queued for later delivery.

Delayed Mac schedules can be edited or cancelled on the Macs that accepted them until their local
30-minute cutoff. A failed update or cancellation stays visible and needs attention on that Mac.

## Optional personal builds

The public direct-download build and any App Store build disable Tor blocking. App-specific
blocking is available in the direct-download build. To opt in locally, copy
[`config/features.personal.example.json`](config/features.personal.example.json)
to `~/.config/maclock/features.json`, set `torBlocking` to `true`, and build with
`MACLOCK_PRIVATE_BUILD=1 ./scripts/build-app.sh`. The personal build reads that file at launch.
The public release script always builds with private features disabled. On first launch after an
upgrade, the public direct-download app restores any saved Brave preference from an older Tor
timer and retires that timer.

Do not start a long timer until a one-minute timer has completed successfully on the current macOS
installation. If the app cannot retain Accessibility or Login Item approval, it fails open and
shows the error when next opened.

## Development

```sh
swift test
./scripts/test-release-tools.sh
./scripts/build-app.sh
codesign --verify --deep --strict --verbose=2 .build/MacLock.app
```

Tests use fake system services and isolated preference domains. They never invoke the real Lock
Screen command, terminate Tor, or modify Brave's real preferences.

Release signing and notarization are documented in [`docs/distribution.md`](docs/distribution.md).

## Contributing

See [`AGENTS.md`](AGENTS.md) for development and review conventions.

## License

[MIT](LICENSE).
