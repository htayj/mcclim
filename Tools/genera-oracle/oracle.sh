#!/usr/bin/env bash
# Drive CLIM 72 on Genera 8.5 through the museum's harness.
#
#   oracle.sh doctor          check tools, archive and artifacts
#   oracle.sh up              boot the clim world and load the guest evaluator
#   oracle.sh eval FILE       evaluate the forms in FILE, print the result plist
#   oracle.sh shot LABEL [X Y W H]
#                             capture the main window, optionally cropped
#   oracle.sh input key NAME... | type [--enter] TEXT | mouse ...
#                             send real input to the main window; the museum
#                             harness documents the arguments
#   oracle.sh symbols         dump the external symbols of the CLIM packages
#   oracle.sh status          is a session running?
#   oracle.sh down            stop the session
#
# eval exits 0 for :ok, 1 for :error, 2 for no answer within ORACLE_TIMEOUT.
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=config.sh
source "$here/config.sh"
memory=${ORACLE_MEMORY:-4G}
timeout=${ORACLE_TIMEOUT:-60}

die() { echo "oracle: $*" >&2; exit 3; }
job() { agent-job --memory-max "$memory" -- "$@"; }
running() { [ -e "$DRIVER/server.lock" ] && ! flock -n "$DRIVER/server.lock" true; }

wait_for() { # FILE SECONDS
    local deadline=$((SECONDS + $2))
    until [ -e "$1" ]; do
        running || return 4
        ((SECONDS < deadline)) || return 1
        sleep .1
    done
}

ask() { # ARG...
    running || die "no session is running; use 'oracle.sh up'"
    local n request rc
    n=$(($(cat "$DRIVER/counter") + 1))
    echo "$n" > "$DRIVER/counter"
    request=$DRIVER/queue/$(printf %06d "$n")
    mkdir "$request"
    printf '%s\0' "$@" > "$request/args"
    touch "$request/go"
    wait_for "$request/done" 240 || [ -e "$request/done" ] || die "harness did not answer: $*"
    cat "$request/out"
    rc=$(cat "$request/rc")
    [ "$rc" = 0 ] || cat "$request/err" >&2
    return "$rc"
}

harness() { ask "$1" --session "$SESSION" "${@:2}"; }

enter() {
    harness type --delay-ms 10 --enter "$1" > /dev/null
    harness wait --seconds 1 > /dev/null
}

up() {
    if running; then die "session $SESSION is already running"; fi
    local other
    other=$(ps -eo pid=,args= | awk '/Genera-[0-9-]*[.][iv]lod/ && !/awk/ && / -world / {print $1; exit}')
    [ -z "$other" ] || die "another Genera session is running (pid $other); not starting"

    mkdir -p "$DRIVER"
    if [ ! -d "$SESSION_DIR/application-media" ]; then
        job "$here/sandbox.sh" --net python3 scripts/genera-computer-use.py \
            prepare-media --session "$SESSION" --archive "$ARCHIVE" > "$DRIVER/prepare-media.log" 2>&1 ||
            die "prepare-media failed; see $DRIVER/prepare-media.log"
    fi
    rm -rf "$DRIVER/queue" "$DRIVER/ready" "$WORK"
    mkdir -p "$DRIVER/queue" "$WORK/req" "$WORK/res"
    echo 0 > "$DRIVER/counter"
    echo 0 > "$DRIVER/requests"
    cp "$here/bootstrap.lisp" "$WORK/bootstrap.lisp"

    touch "$DRIVER/server.lock"
    (
        exec 9< "$DRIVER/server.lock"
        flock -n 9 || exit 1
        exec 8>&-
        exec setsid --fork agent-job --memory-max "$memory" -- \
            "$here/sandbox.sh" bash "$here/server.sh" < /dev/null > "$DRIVER/server.log" 2>&1
    )
    local tries=0
    until running; do ((++tries < 50)) || die "the session host did not start"; sleep .1; done
    wait_for "$DRIVER/ready" 120 || die "sandbox failed; see $DRIVER/server.log"

    trap 'echo "oracle: boot failed, stopping" >&2; down || true' ERR
    harness start --archive "$ARCHIVE" --fresh --application-media --world-profile clim > "$DRIVER/start.json"
    harness wait --window-kind main > /dev/null
    enter '(zl:login "LISP-MACHINE" :host "DIS-EMB-HOST" :load-init-file nil)'
    enter '(setq tv:more-processing-global-enable nil)'
    enter '(fs:set-logical-pathname-host "SYS" :physical-host "DIS-EMB-HOST" :rules nil :site-rules nil :translations (list (list "**;*.*.*" "DIS-EMB-HOST:/var/lib/symbolics/sys.sct/**/*.*")))'
    enter "(load \"$GUEST_WORK/bootstrap.lisp\")"
    if ! wait_for "$WORK/res/ready" 60; then
        shot bootstrap-failed >&2 || true
        false
    fi
    trap - ERR
    echo "up: $SESSION"
}

down() {
    running || { echo "down: no session running"; return 0; }
    local rc=0
    harness stop --timeout 30 > "$DRIVER/stop.json" || rc=$?
    local tries=0
    while running; do ((++tries < 300)) || die "the session host did not exit"; sleep .1; done
    if [ "$rc" = 0 ] || { [ "$rc" = 2 ] &&
        jq -e '[.. | .forced_after_confirmed_shutdown_stall? // empty] | any' "$DRIVER/stop.json" > /dev/null; }; then
        echo "down: $SESSION (harness status $rc)"
    else
        die "stop failed with status $rc; see $DRIVER/stop.json"
    fi
}

evaluate() {
    [ -f "$1" ] || die "no such file: $1"
    running || die "no session is running; use 'oracle.sh up'"
    local n
    n=$(($(cat "$DRIVER/requests") + 1))
    echo "$n" > "$DRIVER/requests"
    cp "$1" "$WORK/req/$n.lisp"
    touch "$WORK/req/$n.go"
    if ! wait_for "$WORK/res/$n.done" "$timeout"; then
        echo "oracle: request $n gave no answer in ${timeout}s; capture $(shot "timeout-$n")" >&2
        touch "$WORK/req/$n.kill"
        wait_for "$WORK/res/$n.killed" 10 ||
            echo "oracle: the guest evaluator is not answering; run 'oracle.sh down' and 'up'" >&2
        return 2
    fi
    cat "$WORK/res/$n.sexp"
    head -c 200 "$WORK/res/$n.sexp" | grep -q ':STATUS :OK'
}

shot() {
    local label=$1 json png
    json=$(harness screenshot --label "$label")
    png=$(jq -r '[.. | strings | select(endswith(".png"))][0]' <<< "$json")
    [ -f "$png" ] || die "no capture in: $json"
    if [ $# = 5 ]; then
        ask crop "$png" "${png%.png}-crop.png" "$4x$5+$2+$3"
        png=${png%.png}-crop.png
    fi
    echo "$(sha256sum "$png" | cut -d' ' -f1)  $png"
}

symbols() {
    evaluate "$here/symbols.lisp"
    cp "$WORK/res/symbols.sexp" "$DRIVER/symbols.sexp"
    echo "$(sha256sum "$DRIVER/symbols.sexp" | cut -d' ' -f1)  $DRIVER/symbols.sexp"
}

mkdir -p "$DRIVER"
command=${1:-}
[ $# = 0 ] || shift
case $command in
    status) if running; then echo running; else echo stopped; fi ;;
    doctor) job "$here/sandbox.sh" python3 scripts/genera-computer-use.py doctor --archive "$ARCHIVE" ;;
    up | down | eval | shot | input | symbols)
        exec 8> "$DRIVER/client.lock"
        flock -w 300 8 || die "another client holds the session"
        case $command in
            up) up ;;
            down) down ;;
            eval) [ $# = 1 ] || die "usage: oracle.sh eval FILE"; evaluate "$1" ;;
            shot) [ $# = 1 ] || [ $# = 5 ] || die "usage: oracle.sh shot LABEL [X Y W H]"; shot "$@" ;;
            input) case ${1:-} in key | type | mouse) harness "$@" > /dev/null ;; *) die "usage: oracle.sh input key|type|mouse ARG..." ;; esac ;;
            symbols) symbols ;;
        esac ;;
    *) sed -n '2,/^set /{/^set /d;s/^# \{0,1\}//;p}' "${BASH_SOURCE[0]}"; exit 3 ;;
esac
