---
name: capture
description: Produce the canonical demo-mode screenshot/recording batch for the README and website, per captures/shots.yaml. Run when asked to refresh release assets, from a plain terminal session on a Mac with a 2x display (not beside a Bitrig harness).
---

# Capturing release assets

> **Host:** this is a build/launch/AX-drive cycle; run it when asked, on any
> Mac with the toolchain — there is no machine gate. The display, not the
> host, decides whether a capture is valid: `assert_2x` in `drivers/lib.zsh`
> guards the 1x trap. **Harness
> gate** as in verify: a Bitrig session does not run this batch.
> `shots.yaml` carries both platforms (#425), and the stills of both are
> staged by the app, not driven: a shot's `env` names a `DemoScene`, and
> a loop reads the frame. `just mac-stills` (captures/drivers/mac-stills.sh)
> launches the Mac app once per still and reads the window — it needs the
> Screen Recording grant on the terminal, not Accessibility, and it
> switches a 1x display to its 2x mode for the run when it has one. `just
> ios-stills` (captures/drivers/ios-stills.sh) boots each simulator
> headless and reads the framebuffer with `simctl io screenshot`; it needs
> no display and no Bitrig, and Accessibility only to turn the iPad for a
> landscape shot (through Xcode's Device Hub). The iOS loop is the one part
> of the batch an SSH session can run.

The contract is `captures/shots.yaml`: one entry per asset with the scene it
must show and the renditions that ship. Read it first — it, not this file, is
the source of truth for what to capture. See `captures/README.md` for the
pipeline overview.

> **Scripted choreography exists** — `captures/drivers/` holds the two
> still loops and committed, window-origin-relative drivers for the
> popover still and every recording (see its README for run order and
> which are verified vs REHEARSE-VERIFY). Prefer running those over
> re-deriving scenes interactively; fall back to hand-driving only when a
> surface changed enough to break a driver, and fold fixes back into the
> scripts — a still that needs a hand is a scene the app should stage
> (`DemoScene`), not a driver to write. Before anything: `assert_2x` in `drivers/lib.zsh`
> guards the 1x-display trap (Screen Sharing virtual display / native-1x
> monitor modes) — captures must be 2x.

## Flow

1. **Build from the commit you'll vouch for, in a worktree.** The provenance
   manifest stamps `HEAD` at export, and the README exports land in the tree
   you run from — so work from a fresh worktree branch off origin/main
   (`git worktree add ~/worktrees/moment-tally/captures-<date> -b
   captures-<date> origin/main`), never a primary checkout. There:
   `just build` (never a bare `swift build`, #408). Quit the installed app
   first — see the two-instances caveat in
   [shared/ax-driving.md](../shared/ax-driving.md). The still loops launch
   the binary themselves, per shot; the recordings need it launched once
   with `./.build/debug/MomentTally --demo` (demo mode never touches the
   Keychain, so the unsigned binary launches with zero prompts).
2. **Walk the shot list.** The stills first, since both loops are
   unattended: `just ios-build sim="iPhone 18 Pro Max"`, then `just
   ios-stills`; then `just mac-stills` (dry-run each once with
   `MT_DRY_RUN=1`). Look at every raw in `captures/raw/` and
   `captures/raw/ios/` against its `scene` before moving on — the same
   `DemoScene` stages a beat on both platforms, so a scene that reads wrong
   on one is wrong on both. Then the driven shots: the popover still and the
   recordings, in the run order of `drivers/README.md`, into
   `captures/raw/` — `<id>.png` for stills, `<id>.mov` for recordings, native
   (2x retina) resolution, no scaling here. Driving and capture techniques
   (element map, window-ID stills, region recordings, all the AX caveats)
   live in [shared/ax-driving.md](../shared/ax-driving.md).
   A partial refresh is fine: capture only the shots whose surfaces changed.
   Outputs with `theme: light` need a second capture of the same scene as
   `<id>-light.png`; the loops take it themselves. For the popover still,
   flip the system appearance with
   `osascript -e 'tell app "System Events" to tell appearance preferences to
   set dark mode to false'`, give the app a beat to re-render, re-stage, and
   capture — and flip dark mode back on when done.
3. **Process:** `just process-captures` (deps: `brew install yq jq ffmpeg
   webp`). Missing raws are listed and skipped.
4. **Export:** `just export-captures` — copies renditions into
   `readme-images/` in this worktree and into a dated worktree of the
   website repo it creates from origin/main (the primary website checkout is
   never written to), and on a complete batch stamps the provenance
   manifests in both. An explicit `[website-dir]` argument overrides the
   destination.
5. **Ship:** review the visual diffs in both worktrees — open each changed
   asset, confirm the scene contract — then commit and push both branches
   and open the paired PRs (pattern: PrimeTime#102 + primetime-website#22).
   The website PR goes via `tea pr create` (internal gitea).

If a surface has visibly changed such that its `scene` description no longer
matches what's best to show, update the shot's `scene` in the same PR.
