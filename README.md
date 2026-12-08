# OpenAuthority log archive

An independently kept, verified copy of the [OpenAuthority](https://github.com/CaramelFox-Networks/OpenAuthority)
transparency log. Every hour a GitHub Actions workflow fetches the log from `https://openauthority.dev/api`,
verifies it with OpenAuthority's independent monitor (`monitor/oa_monitor.py`), and commits what changed.

GitHub runs scheduled workflows on a best-effort basis: runs start late or are skipped (a 6-hourly schedule ran about
1.5 times a day), which is why it asks for one an hour. The monitor warns when the last passing run is more than
12 hours old. GitHub also disables scheduled workflows in a repository with no activity for 60 days; the archive's
own commits count as activity, but if the workflow stops, re-enable it from the Actions tab.

## What is kept

| Path | |
|---|---|
| `archive/log.json` | The full log: every entry with its leaf hash and tree position. |
| `archive/checkpoints/<id>.json` | Every signed checkpoint with its Rekor and RFC 3161 anchors, one file each. See "Rewritten checkpoints" below. |
| `archive/evidence/<sha256>.json` | The raw DNS / RDAP evidence each check references, byte for byte (its SHA-256 is its name). DNSSEC-signed checks include the chain to the root. |
| `archive/tree-head.json`, `archive/public-key.json` | The published tree head and the log's signing key. |
| `archive/snapshot.json` | The current trust store release (also at `openauthority-snapshot.json`, its old path). |
| `state/monitor-state.json` | What the monitor has verified so far: the last verified tree head, every checkpoint seen, every anchor verified. |
| `state/monitor-report.json`, `state/monitor-output.txt` | The last run's results. |

Once a day, the latest verified checkpoint is also published as a release, `checkpoint-<id>`, with the whole archive
attached. (Until 2026-12, every new verified checkpoint got one.)

## What a run checks

Everything the monitor checks: every leaf hash, root, checkpoint signature and chain, inclusion and consistency proof,
Rekor and RFC 3161 anchor, the static tlog mirror at `tlog.openauthority.dev` against the API, the trust store
release against the log, each check's evidence (including DNSSEC
validation to the IANA root), and, from the committed state, that nothing seen before was rewritten or removed.
The state only advances after a run in which every check passed.

A run also checks that no checkpoint already in the archive was rewritten (below).

A run that fails still commits what was fetched (the commit message says `MONITOR FAILED`), and the workflow fails,
so GitHub notifies the repository's watchers. A run that cannot fetch the data commits nothing.

## Rewritten checkpoints

A checkpoint file in this repository can change for ordinary reasons: the API adds a field (2.2 added `note` to
every checkpoint, 3.0 added `signatures`), the log retries an anchor that failed, or it backfills a consistency proof.
What can never change is what the checkpoint signs and commits to. Before each commit,
`scripts/check-checkpoints.sh` compares every changed checkpoint file with the committed one:

- `id`, `tree_size`, `root_hash`, `timestamp`, `previous_checkpoint_hash`, `checkpoint_hash`, `signature`,
  `signatures` and `created_at` must not change (a field that is missing in one and null in the other is the same);
- `rekor_entry_uuid` and `rekor_log_index` may be filled in later, but never changed once set;
- a committed checkpoint file must not disappear.

If any of that happens, the run still commits what it fetched, with `CHECKPOINT REWRITTEN` in the commit message,
and the workflow fails. `scripts/test-check-checkpoints.sh` tests the check.

## Independence

This copy is only as independent as whoever runs it. Anyone can fork this repository, enable Actions, and keep their
own verified history; comparing tree heads across copies is what catches a log that shows different histories to
different people. To pin the monitor to a reviewed version, set the repository variable `OA_MONITOR_REF` to a
commit of `CaramelFox-Networks/OpenAuthority`.

## History

Commits before this workflow (2026-10 to 2026-11-30) hold the daily `openauthority-snapshot.json` and
`snapshot-*` releases from the previous version. Until OpenAuthority 2.0 that snapshot included the full log;
from 2.0 it holds only the trust store release.
