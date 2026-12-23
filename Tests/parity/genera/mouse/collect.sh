#!/usr/bin/env bash
# Click a presentation, then a push button, in a CLIM frame on Genera.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
source "$here/../session.sh"
export ORACLE_TIMEOUT=30
open_session
"$oracle" eval "$here/../guest/streams.lisp"
"$oracle" eval "$here/start.lisp"
for point in "160 125" "300 236"; do
  "$oracle" input mouse click $point
  sleep 2
  "$oracle" eval "$here/inspect.lisp"
done
"$oracle" input mouse move 300 236
"$oracle" input mouse down 1
sleep 1
"$oracle" input mouse up 1
sleep 1
"$oracle" eval "$here/inspect.lisp"
