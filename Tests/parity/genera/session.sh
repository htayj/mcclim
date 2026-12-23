# Sourced by the collectors. Boots the oracle when it is free and arranges for
# it to be stopped. A boot that fails can leave its session host running, so a
# host started from this checkout is stopped before the next attempt. Exits 75
# when the oracle does not become free.
genera=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
tools=$(cd "$genera/../../../Tools/genera-oracle" && pwd -P)
oracle=$tools/oracle.sh

own_session() { pgrep -f "bash $tools/server.sh" > /dev/null; }

open_session() {
  local attempt
  for attempt in $(seq "${ORACLE_ATTEMPTS:-30}"); do
    if [ "$("$oracle" status)" = stopped ]; then
      trap 'if own_session; then "$oracle" down; fi' EXIT
      if "$oracle" up; then return 0; fi
      if own_session; then "$oracle" down; fi
      trap - EXIT
    fi
    [ "$attempt" = "${ORACLE_ATTEMPTS:-30}" ] || sleep 60
  done
  echo "the oracle did not become free" >&2
  exit 75
}
