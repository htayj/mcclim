#!/usr/bin/env bash
# Run COMMAND inside the museum's Guix manifest environment, unprivileged.
# usage: sandbox.sh [--net] COMMAND ARG...
#
# The host has no guix-daemon, so a private daemon runs inside a user namespace
# on the museum's bootstrap store. The museum tree is mounted read-only except
# for its git-ignored build/ and .lm-home/ directories. Everything started here
# dies with this process.
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=config.sh
source "$here/config.sh"

net=(--unshare-net)
if [ "${1:-}" = --net ]; then net=(); shift; fi

guix_root=${GUIX_BOOTSTRAP:-$STATE_ROOT/media-audit-20261206/guix-bootstrap/root}
staging=${VLM_STAGING:-$STATE_ROOT/media-audit-20261206/staging}
profile=/var/guix/profiles/per-user/root/current-guix

for path in "$guix_root/gnu/store" "$guix_root/var/guix/db" "$staging" "$MUSEUM/.lm-home" "$ARCHIVE"; do
    [ -e "$path" ] || { echo "sandbox: missing $path" >&2; exit 3; }
done
mkdir -p "$DRIVER/home"

exec bwrap "${net[@]}" --unshare-user --unshare-pid --die-with-parent \
    --dev /dev --proc /proc --tmpfs /tmp \
    --dir /dev/net --dev-bind /dev/net/tun /dev/net/tun \
    --ro-bind /nix/store /nix/store \
    --ro-bind /run/current-system/sw /run/current-system/sw \
    --ro-bind /bin /bin --ro-bind /usr/bin /usr/bin \
    --ro-bind /etc/resolv.conf /etc/resolv.conf \
    --ro-bind /etc/hosts /etc/hosts \
    --ro-bind /etc/services /etc/services \
    --ro-bind /etc/nsswitch.conf /etc/nsswitch.conf \
    --ro-bind /etc/passwd /etc/passwd --ro-bind /etc/group /etc/group \
    --ro-bind "$(readlink -f /etc/ssl/certs/ca-bundle.crt)" /etc/ssl/certs/ca-certificates.crt \
    --bind "$guix_root/gnu" /gnu \
    --bind "$guix_root/var/guix" /var/guix --tmpfs /var/guix/daemon-socket \
    --ro-bind "$MUSEUM" "$MUSEUM" \
    --bind "$MUSEUM/build" "$MUSEUM/build" \
    --bind "$staging" "$MUSEUM/.lm-home" \
    --ro-bind "$here" "$here" \
    --ro-bind "$ARCHIVE" "$ARCHIVE" \
    --chdir "$MUSEUM" --clearenv \
    --setenv HOME "$DRIVER/home" \
    --setenv PATH "$profile/bin:/run/current-system/sw/bin" \
    --setenv SSL_CERT_FILE /etc/ssl/certs/ca-certificates.crt \
    --setenv GUIX_PROFILE "$profile" \
    --setenv MUSEUM "$MUSEUM" --setenv ARCHIVE "$ARCHIVE" --setenv SESSION "$SESSION" \
    /run/current-system/sw/bin/bash -c '
        set -euo pipefail
        guix-daemon --disable-chroot --max-jobs=1 --cores=2 --no-substitutes &
        daemon=$!
        trap "kill $daemon 2>/dev/null || true; wait $daemon 2>/dev/null || true" EXIT
        for _ in {1..100}; do
            test ! -S /var/guix/daemon-socket/socket || break
            sleep .1
        done
        guix shell -m manifest.scm -- env CC=gcc PYTHONDONTWRITEBYTECODE=1 "$@"
    ' bash "$@"
