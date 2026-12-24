case "${TMPDIR:-}" in
  ''|/tmp|/tmp/|/tmp/nix-shell.*) export TMPDIR=/var/tmp ;;
esac
