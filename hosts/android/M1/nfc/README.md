# M1 NFC host cards (Tasker)

Import `project.prj.xml` in Tasker (long-press Projects tab, Import Project).
It adds the `M1 Host Tag` profile (NFC Tag event, any tag) and the
`M1 Show Host Card` task.

## Tags

Write a single NDEF text record containing only the host ID, e.g. `T2` or `T3`.
Tag content is data, never executed: it must match `^[A-Z0-9_-]{1,32}$` and
appear as an exact line in the allowlist, otherwise the task exits silently.
The tag UID is ignored.

## Files

- `/storage/emulated/0/Download/M1-NFC/hosts.txt`: allowlist, one uppercase ID
  per line. Currently `T2` and `T3` (see `hosts.json`). A missing file means
  no tag is accepted.
- `/storage/emulated/0/Sync/HostCards/<ID>.txt`: optional card text (Syncthing).
  Shown as plain text in a native dialog, capped at 4096 chars. If not yet
  synced, the dialog still shows the label.

The RexPocket label equals the host ID (T3 also lists `T3-ssh`). Confirming
the dialog opens RexPocket (`me.leaver.rexpocket`). Nothing else is launched.

## Test

    node hosts/android/M1/nfc/test_project.js hosts/android/M1/nfc/project.prj.xml

Runs the embedded JavaScript against mocked Tasker functions (valid, unsynced,
markup/shell injection, path traversal, lowercase, missing allowlist, oversize).
