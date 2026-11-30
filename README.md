# OpenAuthority log archive

An independently kept, verified copy of the [OpenAuthority](https://github.com/CaramelFox-Networks/OpenAuthority)
transparency log. Every 6 hours a GitHub Actions workflow fetches the log from `https://openauthority.dev/api`,
verifies it with OpenAuthority's independent monitor (`monitor/oa_monitor.py`), and commits what changed.

## What is kept

| Path | |
|---|---|
| `archive/log.json` | The full log: every entry with its leaf hash and tree position. |
| `archive/checkpoints/<id>.json` | Every signed checkpoint with its Rekor and RFC 3161 anchors, one file each. A checkpoint never changes, so a *modified* file in this repository's history means one was rewritten. |
| `archive/evidence/<sha256>.json` | The raw DNS / RDAP evidence each check references, byte for byte (its SHA-256 is its name). DNSSEC-signed checks include the chain to the root. |
| `archive/tree-head.json`, `archive/public-key.json` | The published tree head and the log's signing key. |
| `archive/snapshot.json` | The current trust store release (also at `openauthority-snapshot.json`, its old path). |
| `state/monitor-state.json` | What the monitor has verified so far: the last verified tree head, every checkpoint seen, every anchor verified. |
| `state/monitor-report.json`, `state/monitor-output.txt` | The last run's results. |

Each new checkpoint that verifies is also published as a release, `checkpoint-<id>`, with the whole archive attached.

## What a run checks

Everything the monitor checks: every leaf hash, root, checkpoint signature and chain, inclusion and consistency proof,
Rekor and RFC 3161 anchor, the trust store release against the log, each check's evidence (including DNSSEC
validation to the IANA root), and, from the committed state, that nothing seen before was rewritten or removed.
The state only advances after a run in which every check passed.

A run that fails still commits what was fetched (the commit message says `MONITOR FAILED`), and the workflow fails,
so GitHub notifies the repository's watchers. A run that cannot fetch the data commits nothing.

## Independence

This copy is only as independent as whoever runs it. Anyone can fork this repository, enable Actions, and keep their
own verified history; comparing tree heads across copies is what catches a log that shows different histories to
different people. To pin the monitor to a reviewed version, set the repository variable `OA_MONITOR_REF` to a
commit of `CaramelFox-Networks/OpenAuthority`.

## History

Commits before this workflow (2026-10 to 2026-11-30) hold the daily `openauthority-snapshot.json` and
`snapshot-*` releases from the previous version. Until OpenAuthority 2.0 that snapshot included the full log;
from 2.0 it holds only the trust store release.
