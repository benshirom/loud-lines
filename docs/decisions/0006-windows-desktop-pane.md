# 0006: Windows desktop pane owned by the desktop window (Progman)

Date: 2026-12-18. Status: accepted for the spike; confirm at Gate A.

## Decision
The pane is the app's own top-level window with three modes (`apps/client/windows/runner/desktop_pane.cpp`):

| Mode | How | Taskbar / Alt+Tab |
|---|---|---|
| Desktop (default) | Owner set to `Progman` (the desktop window), kept at the bottom of the z-order | Hidden (tool window) |
| Pinned | Topmost | Hidden |
| Normal | A plain window | Shown |

- When Explorer restarts, the pane gets the `TaskbarCreated` message and attaches to the new `Progman`.
- If the system minimizes the pane in desktop mode, it restores itself. In the test this was never needed.
- On display, work-area and scale changes it moves back onto a screen if it was left outside.

**Defined behavior for Win+D (WIN-2):** the pane stays on the desktop and can be drawn on.
After Win+D a second time, the user's windows come back over it.

This is the "official way does not exist" risk from plan section 4. Ownership by `Progman` is a
well-known pattern, but it is not documented, so a Windows update may break it. The fallback in the plan
(a normal window at the bottom that restores itself, plus the pin button) stays available. The self-restore
code is already in place.

## Measured (spike S4, 2026-12-18, Ben's PC, Windows 11, one 3440x1440 screen)
| Check | Result | How |
|---|---|---|
| Win+D, desktop mode | **5 of 5** still on screen, **5 of 5** took a real click | `evals/win2_s4.ps1` (automatic) |
| Win+D, pinned mode | 5 of 5, click 5 of 5 | same |
| Win+D, normal mode (control) | 0 of 5: the check does catch a hidden window | same |
| Explorer restart | Re-attached by itself, still on screen after Win+D | `evals/win1_s4_explorer.ps1` (automatic, with Ben's OK) |
| Scale change 100% -> 125% -> 150% | Survived: the log has the dpi changes (120, 144) and Ben drew on it (63 touches). "Still there after Win+D" is Ben's report, plus one scripted Win+D after the changes (visible) | Ben, with the pane's event log |
| Sleep and wake | **Pass (2026-12-19).** Real sleep and wake: the pane logged "going to sleep", "woke up", "display changed", "work area changed"; still visible in desktop mode after a scripted Win+D; Ben drew on it after waking. Evidence `docs/evidence/phase-1/s4-win1-sleep-20261219-035621.json` | `evals/win1_s4_sleep.ps1` (Ben sleeps and wakes the PC by hand) |
| Second monitor added or removed | Not verified: only one screen | - |
| PC restart | Not verified: needs autostart and a saved position (Phase 5) | - |

Evidence: `docs/evidence/phase-1/s4-*.json`.

## Problems found, for Phase 5
- **Minor:** after the scale changes the pane was no longer square (1078 x 696 px at 150%, should be 720 x 720).
  The runner takes the size Windows suggests. The pane should keep its own logical size and place.
- The pane has a normal title bar. A real pane needs no frame and its own move and resize handles.
- Autostart, saved position and mode, and sleep must be tested before WIN-1 can pass in full.
- `pressShowDesktop` and `clickCenter` on the `loudlines/pane` channel exist only for the automatic test. Remove them, or build them only into test builds, before Phase 5.
