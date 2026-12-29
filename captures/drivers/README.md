# Capture drivers

Committed choreography for the `/capture` batch (captures/shots.yaml), so a
re-run is a handful of script invocations instead of an interactive AX
session. Rehearsed 2026-08-13; AX techniques and caveats live in
[.claude/skills/shared/ax-driving.md](../../.claude/skills/shared/ax-driving.md).

All click points are **window-origin-relative** (SwiftUI point layout is
stable across displays); each script resolves the window origin at runtime.
Deps: `cliclick`, `ffmpeg`, `swiftc` (Swift helpers in `.claude/skills/shared/`
compile on demand). `lib.zsh` refuses to run a batch on a 1x display
(`assert_2x` — the Screen Sharing virtual-display trap).

## Stills: two loops, no pointer

Every still but the popover is staged by the app, not by a driver: the
shot's `env` names a `DemoScene`, the app opens on it before its first
frame, and a loop reads the frame. `mac-stills.sh` launches the Mac app
once per shot and reads the window with `screencapture -l` (Screen
Recording grant on the terminal, probed before the first launch — the
grant takes effect when the terminal app relaunches; the appearance flip
needs Automation for System Events). `ios-stills.sh` boots each simulator
and reads the framebuffer with `simctl io screenshot` (no grant, unless a
shot asks for landscape — below). Both loops shoot dark then light, take
shot ids to narrow a re-take, and print the plan under `MT_DRY_RUN=1`. Run
the Mac loop before the drivers, with no other Moment Tally running; it
shares nothing with them but the 2x rule — and it meets that rule on its
own where it can: a 1x display that offers a 2x mode of the same pixel
size (macmini's LG DualUp, native 2880×2560, "looks like 1440×1280" at 2x)
is switched for the run and switched back on exit
(`.claude/skills/shared/displaymode.swift`), the way the appearance is.

## Run order (state pollution matters)

The drivers: the popover still and every recording.

| # | Script | Precondition | Notes |
|---|--------|--------------|-------|
| 1 | `onboarding-motion.zsh` | fresh `--demo` launch, welcome up | verified beats |
| 2 | `history-motion.zsh` | fresh relaunch, onboarding skipped | verified beats; stages and restores its own state |
| 3 | `launcher-motion.zsh` | after 2 | REHEARSE-VERIFY: starts an activity:bike timer |
| 4 | `label-review-motion.zsh` | LAST window recording | REHEARSE-VERIFY: approves the proj→project merge (mutates data) |
| 5 | `popover-motion.zsh` | fresh relaunch, **no app windows** | REHEARSE-VERIFY: solid wallpaper, needs running seed timer |
| 6 | `popover-motion.zsh still` | after 5 | stops timers, captures idle popover still, dark + light |

Between 4 and 5: quit and relaunch `--demo` (resets the merge, the bike timer,
and restores the seeded running timer), skip onboarding, close the main window.

REHEARSE-VERIFY scripts encode the full recipe but haven't produced a shipped
take yet: dry-run them once, eyeball the screenshot/first take, then record.
After any take: `ffprobe` the duration and extract 2–3 beat frames — takes can
end early (see ax-driving.md).

Then: `just process-captures` && `just export-captures` per captures/README.md.

## iOS (#425)

`ios-stills.sh` is the one iOS driver, and it drives almost nothing: the
app stages each `platform: ios` shot from its launch environment and the
script reads the framebuffer with `simctl io screenshot` (see
captures/README.md, "The iOS batch"). It needs no display and no Bitrig;
run it from any terminal after `just ios-build`. The one thing it drives
is orientation: for a shot (or a device) marked `orientation: landscape`
it attaches Xcode's Device Hub to the booted device and clicks Device ›
Orientation through System Events, which needs the Accessibility grant on
the terminal. Device Hub stays open until the device shuts down (quitting
it shuts every simulator down). `MT_DRY_RUN=1` prints the plan with each
frame's orientation. It is independent of the run order above — the Mac
app and the simulators share nothing but the seed.
