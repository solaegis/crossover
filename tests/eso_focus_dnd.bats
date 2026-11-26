#!/usr/bin/env bats

load test_helper

@test "focus-dnd.sh on soft-succeeds when macctl is absent" {
  run env PATH="/usr/bin:/bin" bash "${REPO_ROOT}/scripts/eso/focus-dnd.sh" on
  [ "$status" -eq 0 ]
  [[ "$output" != *"focus: Do Not Disturb on"* ]]
}

@test "focus-dnd.sh off soft-succeeds when macctl is absent" {
  run env PATH="/usr/bin:/bin" bash "${REPO_ROOT}/scripts/eso/focus-dnd.sh" off
  [ "$status" -eq 0 ]
  [[ "$output" != *"focus: restored"* ]]
}

_stub_darwin_macctl_bin() {
  local bin="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "$bin"
  cat >"${bin}/uname" <<'EOF'
#!/usr/bin/env bash
printf 'Darwin\n'
EOF
  cat >"${bin}/macctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${MACCTL_LOG}"
exit 0
EOF
  chmod +x "${bin}/uname" "${bin}/macctl"
  : >"${BATS_TEST_TMPDIR}/macctl.log"
  printf '%s\n' "$bin"
}

@test "focus-dnd.sh on invokes macctl activate for DND mode" {
  local bin
  bin="$(_stub_darwin_macctl_bin)"

  run env PATH="${bin}:/usr/bin:/bin" MACCTL_LOG="${BATS_TEST_TMPDIR}/macctl.log" \
    bash "${REPO_ROOT}/scripts/eso/focus-dnd.sh" on
  [ "$status" -eq 0 ]
  grep -q 'focus mode activate com.apple.donotdisturb.mode.default' "${BATS_TEST_TMPDIR}/macctl.log"
  [[ "$output" == *"focus: Do Not Disturb on"* ]]
}

@test "focus-dnd.sh off invokes macctl stack restore" {
  local bin
  bin="$(_stub_darwin_macctl_bin)"

  run env PATH="${bin}:/usr/bin:/bin" MACCTL_LOG="${BATS_TEST_TMPDIR}/macctl.log" \
    bash "${REPO_ROOT}/scripts/eso/focus-dnd.sh" off
  [ "$status" -eq 0 ]
  grep -q 'focus stack restore' "${BATS_TEST_TMPDIR}/macctl.log"
  [[ "$output" == *"focus: restored prior mode"* ]]
}

@test "focus-dnd.sh on respects ESO_FOCUS_DND_MODE override" {
  local bin
  bin="$(_stub_darwin_macctl_bin)"

  run env PATH="${bin}:/usr/bin:/bin" MACCTL_LOG="${BATS_TEST_TMPDIR}/macctl.log" \
    ESO_FOCUS_DND_MODE="com.apple.focus.personal-time" \
    bash "${REPO_ROOT}/scripts/eso/focus-dnd.sh" on
  [ "$status" -eq 0 ]
  grep -q 'focus mode activate com.apple.focus.personal-time' "${BATS_TEST_TMPDIR}/macctl.log"
}

@test "task eso:start and eso:stop wire focus-dnd.sh" {
  grep -q 'focus-dnd.sh" on' "${REPO_ROOT}/taskfiles/eso.yaml"
  grep -q 'focus-dnd.sh" off' "${REPO_ROOT}/taskfiles/eso.yaml"
}
