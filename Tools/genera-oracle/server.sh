#!/usr/bin/env bash
# Runs inside sandbox.sh for the life of one Genera session. Each directory
# queue/N holds a NUL-separated `args` file for the museum harness; the answer
# is out, err and rc, followed by an empty `done`. The extra verb
# `crop FROM TO GEOMETRY` uses the manifest's ImageMagick.
set -uo pipefail

harness() { python3 "$MUSEUM/scripts/genera-computer-use.py" "$@"; }
driver=$MUSEUM/build/genera-computer-use/$SESSION-driver
queue=$driver/queue
stopped=false

finish() { $stopped || harness stop --session "$SESSION" --timeout 30 > "$driver/stop.json" 2>&1; }
trap finish EXIT
trap 'exit 143' TERM INT

touch "$driver/ready"
until $stopped; do
    for request in "$queue"/*/; do
        [ -f "$request/go" ] && [ ! -f "$request/done" ] || continue
        mapfile -d '' -t args < "$request/args"
        if [ "${args[0]}" = crop ]; then
            convert "${args[1]}" -crop "${args[3]}" +repage -strip -define png:exclude-chunks=date,time "${args[2]}" > "$request/out" 2> "$request/err"
        else
            harness "${args[@]}" > "$request/out" 2> "$request/err"
        fi
        echo $? > "$request/rc"
        [ "${args[0]}" = stop ] && stopped=true
        touch "$request/done"
    done
    sleep .1
done
