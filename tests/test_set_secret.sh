#!/usr/bin/env bash
# Runs scripts/set-secret.sh against a fake gcloud that records what it's given.
set -euo pipefail
cd "$(dirname "$0")/.."

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/gcloud" <<'G'
#!/bin/sh
case "$3" in
  add) echo "add $4 [$(cat)]" >> "$LOG" ;;
  list) printf '5\n4\n3\n1\n' ;;
  destroy) echo "destroy $4" >> "$LOG" ;;
esac
G
chmod +x "$tmp/gcloud"
export PATH="$tmp:$PATH" LOG="$tmp/log"

check() {
  if ! diff "$tmp/want" "$LOG"; then echo "FAIL: $1"; exit 1; fi
  echo "ok: $1"
  : > "$LOG"
}
: > "$LOG"

# shellcheck disable=SC2016 # The dollar sign is deliberate.
printf 'postgres://h/db?a=1 $x\n' | scripts/set-secret.sh my-project orbit DATABASE_URL > /dev/null
# shellcheck disable=SC2016
printf 'add orbit-DATABASE_URL [postgres://h/db?a=1 $x]\ndestroy 3\n' > "$tmp/want"
check "stores the exact value, keeps the previous version and the placeholder"

if printf '' | scripts/set-secret.sh my-project orbit DATABASE_URL 2> /dev/null; then
  echo "FAIL: an empty value was accepted"; exit 1
fi
: > "$tmp/want"
check "an empty value changes nothing"
