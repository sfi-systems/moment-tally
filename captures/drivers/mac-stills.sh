#!/usr/bin/env bash
# Mac stills per captures/shots.yaml: every `platform: mac` still that
# carries an `env`, dark then light, the way the iOS loop shoots the
# simulators (#425). Driverless: the app stages each scene itself from its
# launch environment (DemoScene in MomentTallyCore/DemoMode.swift — the Mac
# shell opens its window on the scene's section before the first frame),
# and `screencapture -l <window id>` reads the window's own backing store,
# shadow and all, the raw the App Store composite expects. No pointer, no
# Accessibility grant: a window-ID still needs only the Screen Recording
# grant on the terminal, and the appearance flip the Automation grant for
# System Events. A still without `env` (the popover, which only a click on
# the status item opens) stays with its driver, popover-motion.zsh still.
#
# Usage: captures/drivers/mac-stills.sh [shot-id ...]
#   MT_THEMES="dark light"   themes (default both)
#   MT_SETTLE=3              seconds from launch before the first look
#   MT_MAX_WAIT=20           seconds after that to wait for the frame to stop changing
#   MT_APP=<path>            the built executable (default: the worktree's `just build` product)
#   MT_ALLOW_1X=1            keep frames from a 1x display — a rehearsal, never a shipped batch
#   MT_DRY_RUN=1             print the plan (theme, shot, env, file); touch nothing
#
# Preconditions: `just build` (never a bare `swift build`, #408), the
# Screen Recording grant on the terminal (checked before the first launch),
# and no other Moment Tally running — two instances fight over the status
# item. The frames must be 2x: a 1x display that offers a 2x mode of the
# same pixel size (macmini's LG DualUp, native 2880x2560, "looks like
# 1440x1280" at 2x) is switched for the run and switched back on exit, like
# the appearance. Raws land in captures/raw/<id>[-light].png; then `just
# process-captures` and `just export-captures`.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SHOTS="$ROOT/captures/shots.yaml"
RAW="$ROOT/captures/raw"
APP="${MT_APP:-$ROOT/.build/debug/MomentTally}"
SETTLE="${MT_SETTLE:-3}"
MAX_WAIT="${MT_MAX_WAIT:-20}"
HELPERS="${CAPTURE_TMP:-${TMPDIR:-/tmp}/capture-helpers}"
DRY="${MT_DRY_RUN:-}"

for tool in yq jq ffmpeg python3 swiftc; do
    command -v "$tool" >/dev/null || { echo "error: '$tool' not found (brew install yq jq ffmpeg)" >&2; exit 1; }
done
[[ -n "$DRY" || -x "$APP" ]] || { echo "error: no executable at $APP — run 'just build' first" >&2; exit 1; }

shots_json() {
    if yq --version 2>&1 | grep -q mikefarah; then yq -o=json '.' "$SHOTS"; else yq -c '.' "$SHOTS"; fi
}
SHOTS_JSON="$(shots_json)"
read -r -a THEMES <<< "${MT_THEMES:-dark light}"
ONLY=("$@")

# The shot ids to take, in manifest order, filtered by the arguments: Mac
# stills with an `env`. The rest of the Mac stills are named once, so a
# batch knows what it still owes the drivers.
shot_ids() {
    jq -r '.shots[] | select((.platform // "mac") == "mac" and .kind == "still" and .env != null) | .id' <<<"$SHOTS_JSON" \
    | while read -r id; do
        if (( ${#ONLY[@]} )); then
            for want in "${ONLY[@]}"; do [[ "$want" == "$id" ]] && { echo "$id"; break; }; done
        else
            echo "$id"
        fi
    done
}
driven="$(jq -r '[.shots[] | select((.platform // "mac") == "mac" and .kind == "still" and .env == null) | .id] | join(", ")' <<<"$SHOTS_JSON")"

# The window list helper (.claude/skills/shared/winlist.swift), compiled on
# demand: CGWindowList needs no Accessibility grant, and the main window is
# the one of ours at least 700 points wide (the popover is 300, and a
# window's name is hidden from processes without the Screen Recording
# grant, so the width is the anchor, not the title).
mkdir -p "$HELPERS"
WINLIST="$HELPERS/winlist"
src="$ROOT/.claude/skills/shared/winlist.swift"
[[ -x "$WINLIST" && "$WINLIST" -nt "$src" ]] || swiftc -O "$src" -o "$WINLIST"
main_window_id() {
    "$WINLIST" MomentTally | awk -F'|' '{ split($4, b, ","); if (b[3] >= 700) { print $1; exit } }'
}
# The display mode helper (.claude/skills/shared/displaymode.swift): the
# main display's current mode, its 2x twin if it has one, and the switch.
DISPLAYMODE="$HELPERS/displaymode"
src="$ROOT/.claude/skills/shared/displaymode.swift"
[[ -x "$DISPLAYMODE" && "$DISPLAYMODE" -nt "$src" ]] || swiftc -O "$src" -o "$DISPLAYMODE"

png_size() { python3 -I -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print("%dx%d" % struct.unpack(">II", d[16:24]))' "$1"; }

# Two frames match when their SSIM is at least 0.998 (the iOS loop's
# threshold): a ticking timer moves far less, a pane still laying out far more.
frames_match() { # <png> <png>
    local all
    all="$(ffmpeg -nostdin -v info -i "$1" -i "$2" -lavfi ssim -f null - 2>&1 | sed -n 's/.*All:\([0-9.]*\).*/\1/p' | tail -1)"
    [[ -n "$all" ]] && awk -v a="$all" 'BEGIN { exit !(a >= 0.998) }'
}

appearance() { # -> dark|light
    [[ "$(osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode')" == true ]] && echo dark || echo light
}
set_appearance() { # <dark|light>
    local flag=false; [[ "$1" == dark ]] && flag=true
    osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $flag" >/dev/null
    sleep 2
}

APP_PID=""
quit_app() {
    if [[ -n "$APP_PID" ]] && kill -0 "$APP_PID" 2>/dev/null; then
        kill "$APP_PID" 2>/dev/null || true
        wait "$APP_PID" 2>/dev/null || true
    fi
    APP_PID=""
}
INITIAL_APPEARANCE=""
RESTORE_MODE=""
cleanup() {
    quit_app
    # Dark is the canonical theme; the batch leaves the system as it found it.
    [[ -n "$INITIAL_APPEARANCE" && "$(appearance)" != "$INITIAL_APPEARANCE" ]] && set_appearance "$INITIAL_APPEARANCE"
    [[ -n "$RESTORE_MODE" ]] && "$DISPLAYMODE" set "$RESTORE_MODE" >/dev/null
    true
}
trap cleanup EXIT

# Launch the app on a scene and wait for its main window.
launch() { # <env assignments...>
    env MOMENTTALLY_DEMO=1 MOMENTTALLY_DEMO_ONBOARDED=1 "$@" "$APP" >/dev/null 2>&1 &
    APP_PID=$!
    local deadline=$(( $(date +%s) + 30 ))
    while (( $(date +%s) < deadline )); do
        [[ -n "$(main_window_id)" ]] && return 0
        sleep 0.5
    done
    echo "    no main window after 30 s" >&2
    return 1
}

# Keep looking every second until two consecutive frames match (or MAX_WAIT
# runs out), and keep that frame. Returns 1 when the frame never settled.
capture_when_stable() { # <out.png>
    local out="$1" prev="" cur id deadline
    sleep "$SETTLE"
    deadline=$(( $(date +%s) + MAX_WAIT ))
    while :; do
        id="$(main_window_id)"
        [[ -n "$id" ]] || { echo "    the main window went away" >&2; return 1; }
        cur="$(mktemp -t mtshot)"; mv "$cur" "$cur.png"; cur="$cur.png"
        screencapture -x -l "$id" "$cur" || { rm -f "$cur" "$prev"; echo "    screencapture failed — is Screen Recording granted to this terminal?" >&2; return 1; }
        if [[ -n "$prev" ]] && frames_match "$prev" "$cur"; then
            mv "$cur" "$out"; chmod 644 "$out"; rm -f "$prev"
            return 0
        fi
        [[ -n "$prev" ]] && rm -f "$prev"
        prev="$cur"
        if (( $(date +%s) >= deadline )); then
            mv "$prev" "$out"; chmod 644 "$out"
            echo "    frame still changing after ${MAX_WAIT}s — kept the last one" >&2
            return 1
        fi
        sleep 1
    done
}

if [[ -n "$DRY" ]]; then
    for theme in "${THEMES[@]}"; do
        suffix=""; [[ "$theme" == light ]] && suffix="-light"
        while read -r id; do
            envs="$(jq -r --arg id "$id" '.shots[] | select(.id == $id) | .env | to_entries | map("\(.key)=\(.value)") | join(" ")' <<<"$SHOTS_JSON")"
            echo "  $theme  $id  [$envs]  → captures/raw/$id$suffix.png"
        done < <(shot_ids)
    done
    [[ -n "$driven" ]] && echo "driven, not in this loop: $driven"
    exit 0
fi

if pgrep -x MomentTally >/dev/null; then
    echo "error: a Moment Tally is already running — quit it first (two instances fight over the status item)" >&2
    exit 1
fi
if system_profiler SPDisplaysDataType 2>/dev/null | grep -q "Screen Sharing Virtual Display" && [[ -z "${MT_ALLOW_1X:-}" ]]; then
    echo "error: Screen Sharing virtual display (1x) — captures must be 2x (MT_ALLOW_1X=1 to rehearse anyway)" >&2
    exit 1
fi
# The grant, before anything is flipped or launched: a window's name is
# hidden from CGWindowList without Screen Recording, and screencapture
# fails with "could not create image". Probe one pixel.
probe="$(mktemp -t mtprobe).png"
if ! screencapture -x -R0,0,1,1 "$probe" 2>/dev/null; then
    rm -f "$probe"
    echo "error: Screen Recording is not granted to this terminal. System Settings › Privacy & Security › Screen & System Audio Recording → turn the terminal app on, then Quit & Reopen it (the grant takes effect on relaunch)." >&2
    exit 1
fi
rm -f "$probe"
# The scale: a 1x display gets its 2x mode for the run when it has one.
mode="$("$DISPLAYMODE")"
if [[ "${mode##* }" == 1x && -z "${MT_ALLOW_1X:-}" ]]; then
    hidpi="$("$DISPLAYMODE" hidpi)"
    if [[ -z "$hidpi" ]]; then
        echo "error: a 1x display with no 2x mode (${mode}) — captures must be 2x (MT_ALLOW_1X=1 to rehearse anyway)" >&2
        exit 1
    fi
    RESTORE_MODE="${mode%% *}"
    echo "==> 1x display: switching to its 2x mode for the run ($("$DISPLAYMODE" set "$hidpi")), back on exit"
    sleep 3
fi

INITIAL_APPEARANCE="$(appearance)"
mkdir -p "$RAW"
taken=0
for theme in "${THEMES[@]}"; do
    set_appearance "$theme"
    suffix=""; [[ "$theme" == light ]] && suffix="-light"
    while read -r id; do
        env_args=()
        while IFS='=' read -r k v; do
            [[ -n "$k" ]] && env_args+=("$k=$v")
        done < <(jq -r --arg id "$id" '.shots[] | select(.id == $id) | .env | to_entries[] | "\(.key)=\(.value)"' <<<"$SHOTS_JSON")
        out="$RAW/$id$suffix.png"
        # One retry: a launch with no window, or a frame that never
        # settles, gets a second launch before it is reported.
        for attempt in 1 2; do
            quit_app
            launch "${env_args[@]}" && capture_when_stable "$out" && break
            (( attempt == 1 )) && echo "    retrying $id" >&2
        done
        quit_app
        [[ -f "$out" ]] || { echo "error: no frame for $id" >&2; exit 1; }
        size="$(png_size "$out")"
        echo "  $theme  $id  $size  → ${out#$ROOT/}"
        # The 2x check (the 2026-08-13 trap): the window is 780 points
        # wide, so a 2x frame is at least 1560 pixels plus the shadow.
        if (( ${size%x*} < 1500 )) && [[ -z "${MT_ALLOW_1X:-}" ]]; then
            rm -f "$out"
            echo "error: $id came out ${size} — a 1x display. Captures must be 2x (MT_ALLOW_1X=1 to rehearse anyway)" >&2
            exit 1
        fi
        taken=$((taken + 1))
    done < <(shot_ids)
done
echo "==> $taken stills in $RAW"
[[ -n "$driven" ]] && echo "    still owed to the drivers: $driven (popover-motion.zsh still)"
true
