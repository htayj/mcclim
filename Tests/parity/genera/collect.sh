#!/usr/bin/env bash
# Collect the expected values from CLIM 72 on Genera, in one short session.
#   collect.sh [BATCH...]
# Waits while another session is running and never stops one it did not start.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
source "$here/session.sh"
export ORACLE_TIMEOUT=${ORACLE_TIMEOUT:-60}
batches=("$@")
[ $# -gt 0 ] || batches=(regions transformations presentations types commands accept layout editor ledger arguments geometry windows shapes sheets names activities histories palettes)

open_session

setup() {
  "$oracle" eval "$here/$1.lisp" || { echo "$1 failed" >&2; exit 1; }
}
setup guest/streams
setup probes/prelude
setup guest/runner
for batch in "${batches[@]}"; do
  case $batch in
    layout | editor | ledger | arguments | windows | shapes | sheets | names | activities | histories | palettes) [ -n "${adapted:-}" ] || { setup guest/adapter; adapted=1; } ;;
  esac
  if "$oracle" eval "$here/probes/$batch.lisp" > "$here/expected/$batch.new"; then
    mv "$here/expected/$batch.new" "$here/expected/$batch.sexp"
    echo "$batch: collected"
  else
    echo "$batch: failed"; head -c 1500 "$here/expected/$batch.new"
    rm "$here/expected/$batch.new"
    "$oracle" eval "$here/guest/partial.lisp" || true
    exit 1
  fi
done
