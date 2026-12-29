# Release-asset capture pipeline

Everything the README and [moment-tally.com](https://moment-tally.com) show is
the app's own demo mode — seeded data, unretouched UI. This directory makes
that capture batch reproducible instead of a per-session improvisation.

| Piece | Role |
| --- | --- |
| `shots.yaml` | The shot list: every asset, the scene it must show, and which renditions ship where. Update a shot's `scene` in the same PR that changes its surface. |
| `raw/` (gitignored) | Native-resolution captures as they come off `screencapture` — `<id>.png` stills (`<id>-light.png` for light-appearance variants), `<id>.mov` recordings. |
| `out/` (gitignored) | Processed renditions (`just process-captures`), staged as `<to>-<file>`: WebP stills, the README GIF, scaled mp4s, App Store composites. |
| `appstore/` (committed) | Mac App Store screenshots: dark and light stills composited onto a flattened 2880×1800 (16:10) canvas — charcoal for dark, light surface grey for the `-light` set — per the App Store Connect spec. Uploaded by hand at submission time. |
| `manifest.json` | Provenance of the last exported batch: app commit, version, date, host, shots covered. `just release` warns when UI sources changed since this commit. |

## Refreshing the batch

1. On a capture host (any Mac with the toolchain, on a 2x display), in a fresh
   moment-tally worktree branch off origin/main
   (`git worktree add ~/worktrees/moment-tally/captures-<date> -b captures-<date>
   origin/main`): `swift build` and launch with `--demo` (quit the installed
   app first). Running the pipeline from that worktree keeps the README
   exports and the provenance commit on the branch, never on a primary
   checkout.
2. Run the `/capture` skill — it drives each scene in `shots.yaml` and lands
   raw captures in `captures/raw/`. Partial refreshes are fine: only the raw
   files present are processed and exported.
3. `just process-captures` — deps: `brew install yq jq ffmpeg webp`.
4. `just export-captures` — copies renditions into `readme-images/` here and
   into a matching dated worktree of the website repo, which it creates from
   origin/main under `~/worktrees/moment-tally-website/` (the primary website
   checkout — `$MOMENTTALLY_WEBSITE_DIR`, default `~/moment-tally-website` — is
   only used as the repo to branch from, never written to). Stamps provenance
   manifests in both. Pass an explicit directory to override the destination.
5. Review the image diffs in both worktrees, commit and push each branch, and
   open the companion PRs (e.g. PrimeTime#102 + primetime-website#22).

## The iOS batch (#425)

Same shot list, a different backend. A `platform: ios` shot is not driven:
the app stages the scene itself from its launch environment
(`MOMENTTALLY_DEMO_SCENE`, one of `DemoScene` in
`Sources/MomentTallyCore/DemoMode.swift`; `MOMENTTALLY_DEMO_CARD` names the
card `launcher-panel` opens), and `simctl io screenshot` reads the
simulator's framebuffer. No window, no Accessibility grant, no Bitrig
session — the loop runs unattended on macmini, one simulator up at a time.
The one thing the app cannot stage is orientation: an iPad app that
supports every orientation follows the device, so a shot marked
`orientation: landscape` needs the simulator turned first (Device Hub ›
Device › Rotate, or Bitrig's orientation setting); the loop warns when
such a frame comes out portrait.

1. `just ios-build sim="iPhone 18 Pro Max"` in the capture worktree.
2. `just ios-stills` — boots each device in `shots.yaml`'s `devices` map,
   sets the 9:41 status bar, shoots every iOS shot dark then light, and
   shuts the device down. `MT_DRY_RUN=1` prints the plan; shot ids,
   `MT_DEVICES` and `MT_THEMES` narrow a re-take. Raws land in
   `captures/raw/ios/<device>/<id>[-light].png`.
3. `just process-captures` and `just export-captures` as above. An iOS
   rendition is the raw's device pixels: the App Store panels are composed
   around them in Paper (file "Moment Tally", page "Store Story Study",
   artboard "Story Board") and exported from there at the App Store Connect
   sizes, so nothing here resizes.

The devices are the App Store Connect screenshot groups: the newest Pro Max
iPhone (1320×2868, covers every iPhone) and the 13-inch iPad Pro
(2064×2752). Look at the first raw of a new Xcode's simulators before a
batch — the sizes follow the device types.
