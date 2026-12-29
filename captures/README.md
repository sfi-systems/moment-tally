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

## The story, on every platform

The App Store sets tell one story in five beats, and both apps stage the
same beats from the same `DemoScene` (`MOMENTTALLY_DEMO_SCENE`, in
`Sources/MomentTallyCore/DemoMode.swift`): the iOS root opens its tab or
canvas, the Mac shell opens its window on the section, both before the
first frame and never under the tour. A Mac still and its iOS counterpart
carry the same `env`, so a scene changes in both batches at once; each
shot's `scene` says what its platform's frame adds.

| Beat | Scene | iOS shot | Mac shot |
| --- | --- | --- | --- |
| 1 — Mark the moment | `launcher-panel` | `ios-launcher-panel` | `launcher-panel` |
| 2 — In your own words | `marks` | `ios-marks` | `label-review` |
| 3 — Your calendar builds itself | `calendar-week` | `ios-calendar` | `calendar` |
| 4 — The time adds up | `history-30d` | `ios-history` | `history` |
| 5 — One app, every device | `launcher` | `ios-launcher` | `launcher` |

`log` (`ios-log`, `log`), `tallies` (`label-sets`) and `settings`
(`settings`) are scenes too, for the README and the website; they are not
beats. The popover is the one Mac still no scene can stage — only a click
on the status item opens it — so it keeps its driver.

## Refreshing the batch

1. On a capture host (any Mac with the toolchain; a 2x display, or a 1x one
   with a 2x mode — the Mac loop switches for the run), in a fresh
   moment-tally worktree branch off origin/main
   (`git worktree add ~/worktrees/moment-tally/captures-<date> -b captures-<date>
   origin/main`): `just build` (never a bare `swift build`, #408) and quit
   the installed app. Running the pipeline from that worktree keeps the
   README exports and the provenance commit on the branch, never on a
   primary checkout.
2. `just mac-stills` — launches the app once per Mac still that carries an
   `env`, dark then light, waits for the frame to stop changing, and reads
   the window with `screencapture -l` (captures/drivers/mac-stills.sh;
   `MT_DRY_RUN=1` prints the plan, shot ids narrow a re-take). No pointer
   and no Accessibility: it needs the Screen Recording grant on the
   terminal (System Settings › Privacy & Security › Screen & System Audio
   Recording, then Quit & Reopen the terminal app — the loop probes it
   first), and the Automation grant for System Events to flip the
   appearance. Raws land in `captures/raw/<id>[-light].png`.
3. The rest is driven: the popover still (`popover-motion.zsh still`) and
   the recordings, in the run order of `drivers/README.md` — the `/capture`
   skill walks it. Partial refreshes are fine: only the raw files present
   are processed and exported.
4. `just process-captures` — deps: `brew install yq jq ffmpeg webp`.
5. `just export-captures` — copies renditions into `readme-images/` here and
   into a matching dated worktree of the website repo, which it creates from
   origin/main under `~/worktrees/moment-tally-website/` (the primary website
   checkout — `$MOMENTTALLY_WEBSITE_DIR`, default `~/moment-tally-website` — is
   only used as the repo to branch from, never written to). Stamps provenance
   manifests in both. Pass an explicit directory to override the destination.
6. Review the image diffs in both worktrees, commit and push each branch, and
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
supports every orientation follows the device. So the loop turns the
device. A shot marked `orientation: landscape` — or every shot of a device
whose `devices` entry says so — attaches Xcode's Device Hub (the
Simulator app of Xcode 27, `DeviceHub.app` beside it) to the booted
device, clicks Device › Orientation › Landscape Left through System
Events, and confirms the turn off a frame before it shoots; a portrait
shot after it turns the device back. That click is the loop's one grant,
Accessibility on the terminal; everything else stays headless. Device Hub
stays open until the device is done — quitting it shuts every simulator
down — and the loop quits it at the end only when it started it. A frame
that still comes out the wrong way is kept and warned about, once per
frame.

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
(2064×2752 portrait, 2752×2064 landscape). The iPad is two keys of the
`devices` map, `ipad` and `ipad-landscape`, the same simulator shot
upright and turned: the store takes a set per orientation, and the loop
files raws and renditions by key, so a landscape-only round is
`MT_DEVICES=ipad-landscape just ios-stills`. Look at the first raw of a new Xcode's simulators before a
batch — the sizes follow the device types.
