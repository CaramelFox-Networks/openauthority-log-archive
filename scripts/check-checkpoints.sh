#!/usr/bin/env bash
# Compare the freshly fetched checkpoint files with the committed ones, and report any checkpoint that was rewritten.
#
#   scripts/check-checkpoints.sh [DIR]     (default: archive/checkpoints; run inside the git checkout, before `git add`)
#
# A checkpoint file can change legitimately: the API adds fields (2.2 added "note", 3.0 "signatures"), the log
# retries anchors that failed (external_anchors), and backfills consistency proofs. So a modified file alone means
# nothing. What can never change once the checkpoint exists is what it signs and commits to:
#
#   IMMUTABLE   must be equal; a field missing in one file and null in the other counts as equal
#   FILL_ONCE   may go from null to a value (an anchor retried later), but never change once set
#
# A committed checkpoint file that disappears is reported too (fetch.sh never deletes one).
# Exit 0 if no checkpoint was rewritten, 1 if one was (each listed on stderr).
set -euo pipefail

DIR="${1:-archive/checkpoints}"
IMMUTABLE='["id","tree_size","root_hash","timestamp","previous_checkpoint_hash","checkpoint_hash","signature","signatures","created_at"]'
FILL_ONCE='["rekor_entry_uuid","rekor_log_index"]'

# The given fields of a checkpoint, missing as null, numbers as strings (the API has served ids both ways)
pick() {
  jq -cS --argjson keys "$1" '. as $c | reduce $keys[] as $k ({}; .[$k] = ($c[$k] // null | if type == "number" then tostring else . end))'
}

rewritten=0
# -z output alternates status and path, each NUL-terminated
while IFS= read -r -d '' status && IFS= read -r -d '' file; do
  if [ "$status" = "D" ]; then
    echo "REWRITTEN: $file was committed but is gone" >&2
    rewritten=1
    continue
  fi
  old=$(git show "HEAD:$file")
  new=$(cat "$file")
  if ! jq -e . >/dev/null 2>&1 <<<"$new"; then
    echo "REWRITTEN: $file is no longer valid JSON" >&2
    rewritten=1
    continue
  fi
  a=$(pick "$IMMUTABLE" <<<"$old")
  b=$(pick "$IMMUTABLE" <<<"$new")
  if [ "$a" != "$b" ]; then
    echo "REWRITTEN: $file: signed fields changed" >&2
    echo "  was: $a" >&2
    echo "  now: $b" >&2
    rewritten=1
  fi
  changed=$(jq -rn --argjson o "$(pick "$FILL_ONCE" <<<"$old")" --argjson n "$(pick "$FILL_ONCE" <<<"$new")" \
    '[$o | keys[] as $k | select($o[$k] != null and $o[$k] != $n[$k]) | "\($k): \($o[$k]) -> \($n[$k])"] | join(", ")')
  if [ -n "$changed" ]; then
    echo "REWRITTEN: $file: $changed" >&2
    rewritten=1
  fi
done < <(git diff -z --name-status --diff-filter=MD HEAD -- "$DIR")

if [ "$rewritten" = 0 ]; then
  echo "checkpoints: none rewritten ($(git diff --name-only --diff-filter=M HEAD -- "$DIR" | wc -l) updated, $(git ls-files --others --exclude-standard -- "$DIR" | wc -l) new)"
fi
exit "$rewritten"
