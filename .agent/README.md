# .agent

Four records, each answering a different question.

| File | Question it answers |
|---|---|
| `decisions.md` | What did we settle, and why? |
| `learned.md` | What has bitten us before? |
| `worklog/` | What happened during this task, including what failed? |
| `inbox-archive/` | What was asked and answered, and when? |

The split matters because they have different lifetimes. A decision stays true until reversed. A
worklog entry is a snapshot and is never edited. An inbox is a live document; its archive is the
record.
