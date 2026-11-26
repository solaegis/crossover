# ESO play session Focus (Do Not Disturb) via macctl

Date: 2026-11-26
Status: approved design

## Goal

While playing ESO, silence interruptions (texts and phone calls) by switching
macOS Focus to **Do Not Disturb**. When the play session ends, restore whatever
Focus was active before start (including "Focus off").

Entry points are **Taskfile only**: `task eso:start` and `task eso:stop`.
Plain `crossover eso start` / `stop` / `quit` must **not** change Focus (same
host-side pattern as `g95nc-mode`, not `awake`).

## Decisions

| Topic | Choice |
| --- | --- |
| Focus mode | Existing **Do Not Disturb** (`com.apple.donotdisturb.mode.default`). Do not create a Gaming Focus. |
| Tooling | [macctl](https://github.com/solaegis/macctl) Focus group (Shortcuts-backed activate/clear + restore stack). |
| Hook surface | `taskfiles/eso.yaml` only (`ignore_error`, like `g95nc-mode`). |
| Restore semantics | Rely on macctl: `mode activate` pushes prior state; if DND is already active, activate no-ops and does **not** push again. `stack restore` pops once on stop. |
| Failure | Soft-fail: missing `macctl`, missing Shortcuts map, FDA denials, or empty stack must not block start/stop. |

## Architecture

```text
task eso:start
  → ensure BetterDisplay (ignore_error)
  → g95nc-mode game (ignore_error)
  → macctl focus mode activate com.apple.donotdisturb.mode.default (ignore_error)
  → crossover eso start   # bottle only: Steam/ESO/TTC + awake

task eso:stop
  → crossover eso stop    # bottle only: quit + awake off
  → macctl focus stack restore (ignore_error)
  → g95nc-mode work (ignore_error)
```

Restore stack lives in macctl (`~/.local/share/macctl/focus_stack.json`). This
repo does not own a parallel Focus state file.

## Components

1. **macctl** (host prerequisite)
   - `macctl focus mode activate com.apple.donotdisturb.mode.default`
   - `macctl focus stack restore`
   - Shortcuts UUID map under `~/.config/macctl/focus_shortcuts` for DND and
     `clear` (already required by macctl Focus docs).

2. **Taskfile hooks** in `taskfiles/eso.yaml`
   - Start: run activate after display preset, before `crossover eso start`.
   - Stop: run restore after `crossover eso stop` (bottle quit first).

3. **Optional thin wrapper** (only if useful for tests/logging)
   e.g. `scripts/eso/focus-dnd.sh on|off` that invokes macctl and exits 0 on
   soft failures. Not required if Taskfile calls `macctl` directly with
   `ignore_error`.

4. **Docs** (`README`, `AGENTS.md`, `CLAUDE.md`)
   Document Taskfile-only Focus behavior and macctl/Shortcuts prerequisites.

## Out of scope

- Creating or configuring a Gaming Focus mode.
- Wiring Focus into `lib/eso_runtime.sh` `eso_start` / `eso_quit` (CLI path).
- Changing DND's allowed people/apps in System Settings (user configures DND
  once for mute texts/calls as desired).
- Dune or other recipes.

## Error handling

- Non-Darwin: skip.
- `macctl` not on `PATH`: skip (warn or silent; prefer a single warn if using a
  wrapper, else Taskfile `ignore_error`).
- Activate/restore non-zero: soft-fail; play session still starts/stops.
- Empty restore stack on stop: soft-fail (macctl already errors; ignore).

## Testing

- Bats: Taskfile or wrapper behavior with stubbed `macctl` (activate/restore
  called with expected args; missing binary soft-succeeds).
- Do **not** require live Focus mutation in CI (Linux runners; no Shortcuts).
- Manual on atreides:
  `macctl focus status describe` → `task eso:start` → status shows DND →
  `task eso:stop` → prior Focus restored; second start while DND active does
  not grow the stack incorrectly.

## Current-tree note

`main` already contains CLI-level helpers (`eso_focus_dnd_on` /
`eso_focus_restore` inside `eso_start` / `eso_quit`). That placement conflicts
with this design's Taskfile-only decision. Implementation must **move** Focus
hooks to `task eso:start` / `eso:stop` and remove them from the CLI path (or
leave no-op stubs only if needed for test exports), then align docs/tests.
