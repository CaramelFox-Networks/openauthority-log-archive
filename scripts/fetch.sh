#!/usr/bin/env bash
# Fetch everything needed to audit OpenAuthority later, into $1 (default: archive/).
#
#   log.json          the full transparency log (every entry, with its leaf hash and position)
#   checkpoints/<id>.json  every signed checkpoint with its Rekor / RFC 3161 anchors, one file each:
#                     a checkpoint never changes, so a modified file in git history means one was rewritten
#   tree-head.json    the published tree head (the latest checkpoint)
#   snapshot.json     the current trust store release (manifest, signature, evidence, tree head)
#   public-key.json   the log's signing key
#   evidence/<sha256>.json  the raw DNS / RDAP evidence each check references, byte for byte
#
# Evidence is content-addressed and never changes, so it is fetched once and its hash checked.
set -euo pipefail

API="${OA_API:-https://openauthority.dev/api}"
OUT="${1:-archive}"
UA="openauthority-log-archive/1 (+https://github.com/CaramelFox-Networks/openauthority-log-archive)"
mkdir -p "$OUT/evidence" "$OUT/checkpoints"

get() { curl -sSf --retry 3 --retry-delay 5 -A "$UA" "$API$1"; }

get "/transparency/tree-head" | jq . > "$OUT/tree-head.json"
get "/transparency/public-key" | jq . > "$OUT/public-key.json"
get "/transparency/snapshot" | jq . > "$OUT/snapshot.json"

# exported_at changes on every request; drop it so a commit means the log changed.
get "/audit/export?format=json" | jq 'del(.exported_at)' > "$OUT/log.json"

page=1
pages=()
while :; do
  body=$(get "/transparency/checkpoints?page=$page&limit=100")
  pages+=("$body")
  total=$(jq '.pagination.totalPages' <<<"$body")
  [ "$page" -ge "$total" ] && break
  page=$((page + 1))
done
printf '%s\n' "${pages[@]}" | jq -c '.checkpoints[]' | while read -r cp; do
  id=$(jq '.id' <<<"$cp")
  jq . <<<"$cp" > "$OUT/checkpoints/$(printf '%06d' "$id").json"
done

# Evidence referenced by log entries: "[evidence sha256:<hex>]"
jq -r '.logs[].details // empty' "$OUT/log.json" \
  | grep -oE 'evidence sha256:[0-9a-f]{64}' | cut -d: -f2 | sort -u \
  | while read -r h; do
      f="$OUT/evidence/$h.json"
      [ -f "$f" ] && continue
      get "/evidence/$h" > "$f.tmp"
      if [ "$(sha256sum "$f.tmp" | cut -d' ' -f1)" != "$h" ]; then
        echo "evidence $h does not match its hash" >&2
        rm -f "$f.tmp"
        exit 1
      fi
      mv "$f.tmp" "$f"
    done

echo "log: $(jq '.logs | length' "$OUT/log.json") entries; checkpoints: $(find "$OUT/checkpoints" -name '*.json' | wc -l);" \
     "evidence: $(find "$OUT/evidence" -name '*.json' | wc -l) documents"
