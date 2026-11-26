#!/usr/bin/env bash
# Activate / restore macOS Focus for task eso:start / eso:stop (macctl).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

# shellcheck source=../../lib/log.sh
source "${REPO_ROOT}/lib/log.sh"

: "${ESO_FOCUS_DND_MODE:=com.apple.donotdisturb.mode.default}"

_eso_focus_dnd_usage() {
  log_error "usage: focus-dnd.sh on|off"
  return 2
}

eso_focus_dnd_on() {
  if [[ "$(uname -s)" != "Darwin" ]]; then
    return 0
  fi
  if ! command -v macctl >/dev/null 2>&1; then
    return 0
  fi
  if macctl focus mode activate "${ESO_FOCUS_DND_MODE}" >/dev/null 2>&1; then
    log_info "focus: Do Not Disturb on"
  else
    log_warn "focus: could not activate Do Not Disturb (macctl)"
  fi
}

eso_focus_restore() {
  if [[ "$(uname -s)" != "Darwin" ]]; then
    return 0
  fi
  if ! command -v macctl >/dev/null 2>&1; then
    return 0
  fi
  if macctl focus stack restore >/dev/null 2>&1; then
    log_info "focus: restored prior mode"
  else
    log_warn "focus: could not restore prior mode (macctl)"
  fi
}

main() {
  case "${1:-}" in
    on) eso_focus_dnd_on ;;
    off) eso_focus_restore ;;
    *) _eso_focus_dnd_usage ;;
  esac
}

main "$@"
