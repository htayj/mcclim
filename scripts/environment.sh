if [ "${MCCLIM_DEVSHELL:-}" != 1 ]; then
  echo "Run this through the flake: nix develop -c $0" >&2
  exit 2
fi

MCCLIM_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
build_cache=${MCCLIM_BUILD_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/mcclim-fork}
source "$MCCLIM_ROOT/scripts/scratch.sh"
scratch=$(mktemp -d "$TMPDIR/mcclim-run.XXXXXX")

use_build_directory() {
  mkdir -p "$1"
  export ASDF_OUTPUT_TRANSLATIONS="$MCCLIM_ROOT:$1"
}

export MCCLIM_ROOT
export CL_SOURCE_REGISTRY="$MCCLIM_ROOT//"
export HOME="$scratch/home"
export XDG_CONFIG_HOME="$HOME/.config" XDG_DATA_HOME="$HOME/.local/share"
export XDG_CACHE_HOME="$HOME/.cache" XDG_CONFIG_DIRS="$HOME/none" XDG_DATA_DIRS="$HOME/none"
mkdir -p "$HOME"
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY

run_to_end() {
  local status=0
  export MCCLIM_RUN_END="$scratch/run-end"
  rm -f "$MCCLIM_RUN_END"
  "$@" || status=$?
  if [ "$status" -eq 0 ] && [ ! -s "$MCCLIM_RUN_END" ]; then
    echo "The run stopped before its end with exit status 0"
    status=125
  fi
  return "$status"
}
