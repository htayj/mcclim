#!/usr/bin/env bash
# From a stopped state: boot, check every probe against probes/*.expected,
# capture a CLIM frame, dump the symbols, stop. Leaves the museum's tracked
# files as they were. Prints one line per check; exits non-zero on any failure.
set -uo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=config.sh
source "$here/config.sh"
oracle=$here/oracle.sh
failures=0

check() { # NAME EXPECTED ACTUAL
    if [ "$2" = "$3" ]; then
        echo "ok    $1"
    else
        echo "FAIL  $1"; printf '  expected: %s\n  actual:   %s\n' "$2" "$3"
        failures=$((failures + 1))
    fi
}

probe() { # NAME
    local result
    result=$("$oracle" eval "$here/probes/$1.lisp")
    printf '%s\n' "$result" > "$DRIVER/$1.sexp"
    check "$1" "$(cat "$here/probes/$1.expected")" \
        "$(printf '%s\n' "$result" | sed '/^ :CLIM-VERSION/,$d;1d')"
}

tracked() { (cd "$MUSEUM" && git status --porcelain --untracked-files=no && git diff | sha256sum); }

[ "$("$oracle" status)" = stopped ] || { echo "a session is already running" >&2; exit 3; }
before=$(tracked)
"$oracle" up || exit 1
trap '"$oracle" down > /dev/null 2>&1' EXIT

probe arithmetic
probe identity
probe encoding
probe error
ORACLE_TIMEOUT=3 "$oracle" eval "$here/probes/runaway.lisp" > /dev/null 2>&1
check runaway-times-out 2 $?
probe arithmetic
probe frame-start
probe frame-inspect
capture=$("$oracle" shot native-frame 100 80 320 160)
check frame-capture "PNG image 320x160" \
    "$(python3 -I -c 'import struct,sys
data = open(sys.argv[1], "rb").read(24)
print("PNG image %dx%d" % struct.unpack(">II", data[16:24]) if data[:8] == b"\x89PNG\r\n\x1a\n" else "not a PNG")' "${capture#*  }")"
echo "      $capture"
probe frame-stop
symbols=$("$oracle" symbols)
check symbols ' :VALUES ((("CLIM" 1394) ("CLIM-SYS" 32) ("CLIM-LISP" 1007) ("CLIM-SILICA" 238)))' \
    "$(printf '%s\n' "$symbols" | sed -n '/^ :VALUES/p')"
echo "      ${symbols##*$'\n'}"
trap - EXIT
"$oracle" down
check down 0 $?
check stopped stopped "$("$oracle" status)"
check museum-tracked-files "$before" "$(tracked)"

[ "$failures" = 0 ] && echo "selftest: passed" || echo "selftest: $failures failed"
[ "$failures" = 0 ]
