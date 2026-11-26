#!/usr/bin/env bats

load test_helper

setup() {
  export HOME="${BATS_TEST_TMPDIR}/home"
  mkdir -p "${HOME}"
  export ESO_BETTERDISPLAY_APP="${BATS_TEST_TMPDIR}/missing/BetterDisplay.app"
  export ESO_BETTERDISPLAY_WAIT_SEC=1
  export ESO_BETTERDISPLAY_SETTLE_SEC=0
}

@test "eso_ensure_betterdisplay skips when BetterDisplay is not installed" {
  local open_log="${BATS_TEST_TMPDIR}/open.log"
  : >"${open_log}"

  run env HOME="${HOME}" ESO_BETTERDISPLAY_APP="${ESO_BETTERDISPLAY_APP}" \
    OPEN_LOG="${open_log}" bash -c '
    source "'"${REPO_ROOT}"'/lib/log.sh"
    source "'"${REPO_ROOT}"'/lib/eso_runtime.sh"
    uname() { printf "Darwin\n"; }
    open() { printf "%s\n" "$*" >>"${OPEN_LOG}"; }
    pgrep() { return 1; }
    export -f uname open pgrep
    eso_ensure_betterdisplay
  '
  [ "$status" -eq 0 ]
  [[ ! -s "$open_log" ]]
}

@test "eso_ensure_betterdisplay skips when BetterDisplay is already running" {
  local open_log="${BATS_TEST_TMPDIR}/open.log"
  local app="${BATS_TEST_TMPDIR}/Applications/BetterDisplay.app"
  mkdir -p "$app"
  : >"${open_log}"

  run env HOME="${HOME}" ESO_BETTERDISPLAY_APP="${app}" \
    OPEN_LOG="${open_log}" bash -c '
    source "'"${REPO_ROOT}"'/lib/log.sh"
    source "'"${REPO_ROOT}"'/lib/eso_runtime.sh"
    uname() { printf "Darwin\n"; }
    open() { printf "%s\n" "$*" >>"${OPEN_LOG}"; }
    pgrep() { return 0; }
    export -f uname open pgrep
    eso_ensure_betterdisplay
  '
  [ "$status" -eq 0 ]
  [[ ! -s "$open_log" ]]
}

@test "eso_ensure_betterdisplay launches BetterDisplay when installed and not running" {
  local open_log="${BATS_TEST_TMPDIR}/open.log"
  local app="${BATS_TEST_TMPDIR}/Applications/BetterDisplay.app"
  mkdir -p "$app"
  : >"${open_log}"

  run env HOME="${HOME}" ESO_BETTERDISPLAY_APP="${app}" \
    ESO_BETTERDISPLAY_SETTLE_SEC=0 OPEN_LOG="${open_log}" bash -c '
    source "'"${REPO_ROOT}"'/lib/log.sh"
    source "'"${REPO_ROOT}"'/lib/eso_runtime.sh"
    uname() { printf "Darwin\n"; }
    open() { printf "%s\n" "$*" >>"${OPEN_LOG}"; touch "${OPEN_LOG}.launched"; }
    pgrep() {
      if [[ -f "${OPEN_LOG}.launched" ]]; then
        return 0
      fi
      return 1
    }
    sleep() { return 0; }
    export -f uname open pgrep sleep
    eso_ensure_betterdisplay
  '
  [ "$status" -eq 0 ]
  grep -q -- '-g' "$open_log"
  grep -q -- "${app}" "$open_log"
  [[ "$output" == *"BetterDisplay"* ]]
}

@test "eso_ensure_betterdisplay is a no-op on non-Darwin" {
  local open_log="${BATS_TEST_TMPDIR}/open.log"
  local app="${BATS_TEST_TMPDIR}/Applications/BetterDisplay.app"
  mkdir -p "$app"
  : >"${open_log}"

  run env HOME="${HOME}" ESO_BETTERDISPLAY_APP="${app}" \
    OPEN_LOG="${open_log}" bash -c '
    source "'"${REPO_ROOT}"'/lib/log.sh"
    source "'"${REPO_ROOT}"'/lib/eso_runtime.sh"
    uname() { printf "Linux\n"; }
    open() { printf "%s\n" "$*" >>"${OPEN_LOG}"; }
    pgrep() { return 1; }
    export -f uname open pgrep
    eso_ensure_betterdisplay
  '
  [ "$status" -eq 0 ]
  [[ ! -s "$open_log" ]]
}

@test "task eso:start ensures BetterDisplay before g95nc-mode" {
  grep -n 'ensure-betterdisplay\|eso_ensure_betterdisplay' "${REPO_ROOT}/taskfiles/eso.yaml"
  grep -q 'g95nc-mode' "${REPO_ROOT}/taskfiles/eso.yaml"
}
