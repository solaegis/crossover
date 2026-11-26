# ESO Focus DND (Taskfile + macctl) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move Do Not Disturb Focus activate/restore from `crossover eso start/stop` into `task eso:start` / `task eso:stop` only, using macctl's Focus stack.

**Architecture:** A small `scripts/eso/focus-dnd.sh` wrapper soft-fails like BetterDisplay ensure. Taskfile calls it around bottle start/stop. Remove `eso_focus_*` from `lib/eso_runtime.sh` so CLI start/quit no longer touch Focus. Keep restore stack ownership in macctl (`~/.local/share/macctl/focus_stack.json`).

**Tech Stack:** Bash 3.2, go-task, bats, macctl Focus (`mode activate` / `stack restore`), Shortcuts UUID map.

## Global Constraints

- Focus mode id: `com.apple.donotdisturb.mode.default` (override via `ESO_FOCUS_DND_MODE`).
- Taskfile-only hooks; `crossover eso start` / `stop` / `quit` must not change Focus.
- Soft-fail: missing macctl, non-Darwin, activate/restore failure never fail the Task.
- No new Gaming Focus; no repo-owned Focus state file.
- Never use the em dash character in commits, docs, or comments.
- No AI/tool attributions in commits.

## File map

| File | Responsibility |
| --- | --- |
| `scripts/eso/focus-dnd.sh` | `on` / `off` wrapper around macctl (create) |
| `taskfiles/eso.yaml` | Call wrapper on start/stop with `ignore_error` (modify) |
| `lib/eso_runtime.sh` | Remove Focus helpers and call sites (modify) |
| `tests/eso_focus_dnd.bats` | Wrapper + Taskfile wiring tests (create) |
| `tests/bin_crossover_eso.bats` | Drop Focus stubs/exports and CLI Focus test (modify) |
| `tests/test_helper.bash` | Drop `eso_focus_*` from export list (modify) |
| `README.md`, `AGENTS.md`, `CLAUDE.md` | Taskfile-only Focus docs (modify) |

---

### Task 1: focus-dnd.sh wrapper + bats

**Files:**
- Create: `scripts/eso/focus-dnd.sh`
- Create: `tests/eso_focus_dnd.bats`
- Modify: none yet for Taskfile (Task 2)

**Interfaces:**
- Consumes: `macctl` on `PATH`; optional `ESO_FOCUS_DND_MODE` (default `com.apple.donotdisturb.mode.default`)
- Produces: `scripts/eso/focus-dnd.sh on|off` exit 0 always for soft-fail paths; logs via `lib/log.sh`

- [ ] **Step 1: Write the failing bats tests**

Create `tests/eso_focus_dnd.bats`:

```bash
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

@test "focus-dnd.sh on invokes macctl activate for DND mode" {
  local bin="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "$bin"
  cat >"${bin}/macctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${MACCTL_LOG}"
exit 0
EOF
  chmod +x "${bin}/macctl"
  : >"${BATS_TEST_TMPDIR}/macctl.log"

  run env PATH="${bin}:/usr/bin:/bin" MACCTL_LOG="${BATS_TEST_TMPDIR}/macctl.log" \
    bash "${REPO_ROOT}/scripts/eso/focus-dnd.sh" on
  [ "$status" -eq 0 ]
  grep -q 'focus mode activate com.apple.donotdisturb.mode.default' "${BATS_TEST_TMPDIR}/macctl.log"
  [[ "$output" == *"focus: Do Not Disturb on"* ]]
}

@test "focus-dnd.sh off invokes macctl stack restore" {
  local bin="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "$bin"
  cat >"${bin}/macctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${MACCTL_LOG}"
exit 0
EOF
  chmod +x "${bin}/macctl"
  : >"${BATS_TEST_TMPDIR}/macctl.log"

  run env PATH="${bin}:/usr/bin:/bin" MACCTL_LOG="${BATS_TEST_TMPDIR}/macctl.log" \
    bash "${REPO_ROOT}/scripts/eso/focus-dnd.sh" off
  [ "$status" -eq 0 ]
  grep -q 'focus stack restore' "${BATS_TEST_TMPDIR}/macctl.log"
  [[ "$output" == *"focus: restored prior mode"* ]]
}

@test "focus-dnd.sh on respects ESO_FOCUS_DND_MODE override" {
  local bin="${BATS_TEST_TMPDIR}/bin"
  mkdir -p "$bin"
  cat >"${bin}/macctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${MACCTL_LOG}"
exit 0
EOF
  chmod +x "${bin}/macctl"
  : >"${BATS_TEST_TMPDIR}/macctl.log"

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
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `bats tests/eso_focus_dnd.bats`
Expected: FAIL (script missing and/or Taskfile not wired)

- [ ] **Step 3: Implement `scripts/eso/focus-dnd.sh`**

```bash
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
```

Make executable: `chmod +x scripts/eso/focus-dnd.sh`

- [ ] **Step 4: Run wrapper-only tests (skip Taskfile wiring for now)**

Run: `bats tests/eso_focus_dnd.bats`
Expected: wrapper tests PASS; Taskfile wiring test still FAIL until Task 2

If you prefer green CI mid-plan, temporarily comment out the Taskfile wiring test until Task 2, then re-enable. Prefer leaving it failing only within this uncommitted Task 1+2 batch.

- [ ] **Step 5: Commit wrapper + tests (optional mid-point)**

```bash
git add scripts/eso/focus-dnd.sh tests/eso_focus_dnd.bats
git commit -m "$(cat <<'EOF'
feat(eso): add focus-dnd.sh macctl wrapper for play sessions

Soft-fail on/off around macctl Focus activate and stack restore.
EOF
)"
```

Only commit if Taskfile wiring test is deferred or already green; otherwise continue into Task 2 before committing.

---

### Task 2: Taskfile hooks + remove CLI Focus

**Files:**
- Modify: `taskfiles/eso.yaml`
- Modify: `lib/eso_runtime.sh` (remove Focus helpers and call sites ~189-222, `eso_focus_dnd_on` in `eso_start`, `eso_focus_restore` in `eso_quit_game_only` / `eso_quit_full`)
- Modify: `tests/bin_crossover_eso.bats` (remove stubs/exports and `@test "eso_focus helpers..."`)
- Modify: `tests/test_helper.bash` (remove `eso_focus_dnd_on` / `eso_focus_restore` from export list)

**Interfaces:**
- Consumes: `scripts/eso/focus-dnd.sh` from Task 1
- Produces: Taskfile start/stop Focus behavior; CLI start/quit Focus-free

- [ ] **Step 1: Update `taskfiles/eso.yaml` start/stop**

`start` cmds become:

```yaml
  start:
    desc: Ensure play session (Steam/ESO + TTC); skips pieces already up per eso status; then task eso:stop when done
    env:
      CROSSOVER_BOTTLE: "{{.ESO_BOTTLE}}"
    cmds:
      - cmd: bash "{{.REPO_ROOT}}/scripts/eso/ensure-betterdisplay.sh"
        ignore_error: true
      - cmd: '[ ! -x "{{.G95NC_MODE}}" ] || "{{.G95NC_MODE}}" game'
        ignore_error: true
      - cmd: bash "{{.REPO_ROOT}}/scripts/eso/focus-dnd.sh" on
        ignore_error: true
      - '{{.CROSSOVER_CLI}} eso start'
```

`stop` cmds become:

```yaml
  stop:
    desc: Clean bottle exit (wineboot end-session, wineserver kill, clear TTC_Lock)
    env:
      CROSSOVER_BOTTLE: "{{.ESO_BOTTLE}}"
    cmds:
      - '{{.CROSSOVER_CLI}} eso stop {{.CLI_ARGS}}'
      - cmd: bash "{{.REPO_ROOT}}/scripts/eso/focus-dnd.sh" off
        ignore_error: true
      - cmd: '[ ! -x "{{.G95NC_MODE}}" ] || "{{.G95NC_MODE}}" work'
        ignore_error: true
```

- [ ] **Step 2: Remove Focus from `lib/eso_runtime.sh`**

Delete the block:

```bash
# macctl Focus mode for play sessions (override with ESO_FOCUS_DND_MODE).
: "${ESO_FOCUS_DND_MODE:=com.apple.donotdisturb.mode.default}"

eso_focus_dnd_on() { ... }
eso_focus_restore() { ... }
```

Remove the call `eso_focus_dnd_on` from `eso_start` (leave `eso_awake_on`).
Remove `eso_focus_restore` from `eso_quit_game_only` and `eso_quit_full` (leave `eso_awake_off`).

- [ ] **Step 3: Clean bats stubs**

In `tests/bin_crossover_eso.bats`:
- Remove every `eso_focus_dnd_on() { return 0; }` / `eso_focus_restore() { return 0; }` stub and drop those names from `export -f` lines.
- Delete the entire test `"eso_focus helpers soft-succeed when macctl is absent from PATH"`.

In `tests/test_helper.bash`, remove:

```bash
  eso_focus_dnd_on \
  eso_focus_restore \
```

from the export list.

- [ ] **Step 4: Run focused tests**

Run:

```bash
bats tests/eso_focus_dnd.bats tests/bin_crossover_eso.bats tests/eso_betterdisplay.bats
```

Expected: all PASS

- [ ] **Step 5: Commit**

```bash
git add scripts/eso/focus-dnd.sh tests/eso_focus_dnd.bats taskfiles/eso.yaml \
  lib/eso_runtime.sh tests/bin_crossover_eso.bats tests/test_helper.bash
git commit -m "$(cat <<'EOF'
feat(eso): move Focus DND to task eso:start/stop via macctl

Activate Do Not Disturb and restore prior Focus only from the Taskfile,
matching g95nc-mode host hooks instead of the bottle CLI.
EOF
)"
```

---

### Task 3: Docs alignment

**Files:**
- Modify: `README.md` (eso:start / eso:stop rows)
- Modify: `AGENTS.md` (Learned Workspace Facts Focus bullets)
- Modify: `CLAUDE.md` (Focus note)
- Modify: `docs/superpowers/specs/2026-11-26-eso-focus-dnd-design.md` current-tree note (optional: mark resolved)

- [ ] **Step 1: Update docs to Taskfile-only**

README rows:

```markdown
| `task eso:start` | Start Steam + ESO (`-applaunch 306130`) + TTC (detached); awake on; Focus → Do Not Disturb via [macctl](https://github.com/solaegis/macctl) (`scripts/eso/focus-dnd.sh`, soft-fail) |
| `task eso:stop` | Clean bottle exit (`-- --keep-steam` for softer quit); awake off; restore prior Focus via macctl stack (`focus-dnd.sh off`) |
```

CLAUDE.md Focus bullet:

```markdown
- Focus: `task eso:start` runs `scripts/eso/focus-dnd.sh on` (macctl activate Do Not
  Disturb, pushes prior mode); `task eso:stop` runs `focus-dnd.sh off` (stack restore).
  Soft-fail if macctl or Shortcuts mappings are missing. CLI `eso start`/`stop` do not
  change Focus.
```

AGENTS.md: remove Focus from the CLI start/quit sentence; document Focus under primary entry points for `task eso:start` / `eso:stop` only.

- [ ] **Step 2: Run full check**

Run: `task check`
Expected: lint + format + tests PASS

- [ ] **Step 3: Commit**

```bash
git add README.md AGENTS.md CLAUDE.md docs/superpowers/specs/2026-11-26-eso-focus-dnd-design.md
git commit -m "$(cat <<'EOF'
docs(eso): document Taskfile-only Focus DND via macctl

Align README, AGENTS, and CLAUDE with focus-dnd.sh start/stop hooks.
EOF
)"
```

- [ ] **Step 4: Manual smoke on atreides (optional)**

```bash
macctl focus status describe
macctl focus mode activate com.apple.donotdisturb.mode.default --dry-run
# If DND shortcut mapped:
task eso:start   # then status should show DND once bottle path runs
task eso:stop
macctl focus status describe
macctl focus stack list
```

---

## Spec coverage self-review

| Spec requirement | Task |
| --- | --- |
| DND mode id + macctl activate/restore | Task 1-2 |
| Taskfile-only hooks / ignore_error | Task 2 |
| No CLI Focus | Task 2 |
| Soft-fail missing macctl | Task 1 tests |
| No Gaming Focus / no repo state file | satisfied by design (no work) |
| Docs | Task 3 |
| Relocate existing CLI helpers | Task 2 |
| Bats without live Focus in CI | Task 1 stubs |

## Placeholder scan

No TBD/TODO placeholders. Commands and file paths are concrete.
