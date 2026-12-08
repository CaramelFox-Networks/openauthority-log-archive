#!/usr/bin/env bash
# Tests for check-checkpoints.sh, in a throwaway git repository. Run: scripts/test-check-checkpoints.sh
set -euo pipefail

CHECK="$(cd "$(dirname "$0")" && pwd)/check-checkpoints.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
git init -q .
git config user.name test
git config user.email test@example.invalid
mkdir -p archive/checkpoints

cp1='{"id": 1, "tree_size": 4, "root_hash": "aa", "timestamp": "2026-12-01T00:00:00Z", "signature": "sig1",
      "previous_checkpoint_hash": null, "checkpoint_hash": "c1", "created_at": "2026-12-01 00:00:01",
      "external_anchors": [], "rekor_entry_uuid": null, "rekor_log_index": null, "consistency_proof": null}'
cp2='{"id": 2, "tree_size": 6, "root_hash": "bb", "timestamp": "2026-12-01T01:00:00Z", "signature": "sig2",
      "previous_checkpoint_hash": "c1", "checkpoint_hash": "c2", "created_at": "2026-12-01 01:00:01",
      "external_anchors": [{"type": "rekor"}], "rekor_entry_uuid": "u2", "rekor_log_index": 7, "consistency_proof": null}'
echo "$cp1" > archive/checkpoints/000001.json
echo "$cp2" > archive/checkpoints/000002.json
git add -A && git commit -qm base

pass=0
fail=0
expect() {   # expect <description> <0|1> ; runs the check, then restores the committed files
  local want=$2 got=0
  "$CHECK" archive/checkpoints >/dev/null 2>&1 || got=$?
  if [ "$got" = "$want" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $1 (exit $got, expected $want)"; fi
  git checkout -q -- . && git clean -qfd
}
edit() { jq "$2" "archive/checkpoints/$1" > tmp && mv tmp "archive/checkpoints/$1"; }

expect "nothing changed" 0
edit 000001.json '.note = null | .signatures = null'; expect "the API adds fields (null)" 0
edit 000001.json '.external_anchors = [{"type": "rekor"}] | .rekor_entry_uuid = "u1" | .rekor_log_index = 9'
expect "an anchor retried later fills its fields" 0
edit 000002.json '.consistency_proof = {"proof": ["x"]}'; expect "a consistency proof backfilled" 0
edit 000002.json '.id = "2" | .tree_size = "6"'; expect "numbers served as strings" 0
echo '{"id": 3}' > archive/checkpoints/000003.json; expect "a new checkpoint" 0
edit 000001.json '.root_hash = "ff"'; expect "root changed" 1
edit 000002.json '.signature = "forged"'; expect "signature changed" 1
edit 000001.json '.signatures = {"ed25519": "x", "ml-dsa-65": "y"}'; expect "hybrid signatures added to an old checkpoint" 1
edit 000002.json '.previous_checkpoint_hash = "c0"'; expect "chain changed" 1
edit 000002.json '.rekor_entry_uuid = "other"'; expect "a recorded Rekor entry replaced" 1
edit 000002.json '.rekor_entry_uuid = null'; expect "a recorded Rekor entry removed" 1
edit 000002.json 'del(.timestamp)'; expect "a signed field removed" 1
rm archive/checkpoints/000002.json; expect "a committed checkpoint deleted" 1
echo 'not json' > archive/checkpoints/000001.json; expect "a checkpoint no longer JSON" 1

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
