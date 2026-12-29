#!/usr/bin/env bash
# iOS stills per captures/shots.yaml (#425): every `platform: ios` shot, on
# every device it lists, dark then light. Headless and driverless — the app
# stages each scene itself from its launch environment (DemoScene in
# MomentTallyCore/DemoMode.swift), and `simctl io screenshot` reads the
# device framebuffer, so no window, Accessibility grant or Bitrig session
# is involved. One simulator is up at a time (macmini has 8 GB).
#
# Usage: captures/drivers/ios-stills.sh [shot-id ...]
#   MT_DEVICES="iphone ipad"   device keys to shoot (default: every key in shots.yaml)
#   MT_THEMES="dark light"     themes (default both)
#   MT_SETTLE=15               seconds from launch before the first look; a cold launch on
#                              macmini draws its first frame after 3–8 s and loads data after
#   MT_MAX_WAIT=40             seconds after that to wait for the frame to stop changing
#   MT_APP=<path>              the built .app (default: the worktree's ios-dd product)
#   MT_KEEP_BOOTED=1           leave the simulators booted afterwards (and DeviceHub open: quitting it
#                              shuts every device down)
#   MT_DEVICE_HUB=<path>       DeviceHub.app (default: the selected Xcode's)
#   MT_DRY_RUN=1               print the plan (device, theme, shot, env, file); touch nothing
#
# Orientation is the one thing the app cannot stage — an iPad app that
# supports every orientation follows the device, and a geometry request is
# ignored — so a shot whose orientation (its own, or its device's default
# in shots.yaml) is `landscape` turns the device through DeviceHub (Xcode
# 27's Simulator.app): the loop opens the device's window there and picks
# Device › Orientation › Landscape Left with System Events. That one step
# needs a GUI login session and the Accessibility grant on the terminal
# (a tmux started from Terminal.app has it; an SSH session does not). When
# it fails the loop says so, shoots on, and warns on each portrait frame
# that wanted landscape, as before.
#
# Precondition: a simulator build of the app — `just ios-build sim="<a
# simulator xcodebuild resolves by name>"`, or, on a host where the name
# lookup fails (macmini), the generic destination:
#   xcodebuild -project ios/MomentTally.xcodeproj -scheme MomentTallyIOSApp \
#     -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/ios-dd build
# One build serves every device. Raws land in captures/raw/ios/<device>/
# <id>[-light].png; then `just process-captures` and `just export-captures`.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SHOTS="$ROOT/captures/shots.yaml"
RAW="$ROOT/captures/raw/ios"
APP="${MT_APP:-$ROOT/.build/ios-dd/Build/Products/Debug-iphonesimulator/Moment Tally.app}"
BUNDLE=com.streetfortress.MomentTally
SETTLE="${MT_SETTLE:-15}"
MAX_WAIT="${MT_MAX_WAIT:-40}"
DEVICE_HUB="${MT_DEVICE_HUB:-$(xcode-select -p)/../Applications/DeviceHub.app}"

for tool in yq jq python3 ffmpeg; do
    command -v "$tool" >/dev/null || { echo "error: '$tool' not found (brew install yq jq)" >&2; exit 1; }
done
DRY="${MT_DRY_RUN:-}"
[[ -n "$DRY" || -d "$APP" ]] || { echo "error: no app at $APP — build for the simulator first (see the header)" >&2; exit 1; }

# shots.yaml as JSON. Two tools answer to `yq`: mikefarah's (brew) takes
# `-o=json`, kislyuk's (pip) is a jq front end and takes jq's flags.
shots_json() {
    if yq --version 2>&1 | grep -q mikefarah; then yq -o=json '.' "$SHOTS"; else yq -c '.' "$SHOTS"; fi
}
SHOTS_JSON="$(shots_json)"

devices_default="$(jq -r '.devices | keys[]' <<<"$SHOTS_JSON" | paste -sd' ' -)"
read -r -a DEVICES <<< "${MT_DEVICES:-$devices_default}"
read -r -a THEMES <<< "${MT_THEMES:-dark light}"
ONLY=("$@")

# The shot ids to take, in manifest order, filtered by the arguments.
shot_ids() {
    jq -r '.shots[] | select(.platform == "ios" and .kind == "still") | .id' <<<"$SHOTS_JSON" \
    | while read -r id; do
        if (( ${#ONLY[@]} )); then
            for want in "${ONLY[@]}"; do [[ "$want" == "$id" ]] && { echo "$id"; break; }; done
        else
            echo "$id"
        fi
    done
}

udid_for() { # <simulator name> -> udid, creating the device on the newest iOS runtime if absent
    local name="$1" udid
    udid="$(xcrun simctl list devices available -j | jq -r --arg n "$name" \
        '[.devices[][] | select(.name == $n)][0].udid // empty')"
    if [[ -z "$udid" ]]; then
        local type runtime
        type="$(xcrun simctl list devicetypes -j | jq -r --arg n "$name" '.devicetypes[] | select(.name == $n) | .identifier')"
        [[ -n "$type" ]] || { echo "error: no simulator or device type named \"$name\"" >&2; exit 1; }
        runtime="$(xcrun simctl list runtimes -j | jq -r '[.runtimes[] | select(.platform == "iOS" and .isAvailable)] | sort_by(.version | split(".") | map(tonumber)) | last | .identifier')"
        udid="$(xcrun simctl create "$name" "$type" "$runtime")"
        echo "created $name ($udid)" >&2
    fi
    echo "$udid"
}

# Two frames match when their SSIM is at least 0.998: a ticking timer or a
# blinking caret moves far less than that, a view still loading its data
# (an empty donut filling in, a list arriving) moves far more.
frames_match() { # <png> <png>
    local all
    all="$(ffmpeg -nostdin -v info -i "$1" -i "$2" -lavfi ssim -f null - 2>&1 | sed -n 's/.*All:\([0-9.]*\).*/\1/p' | tail -1)"
    [[ -n "$all" ]] && awk -v a="$all" 'BEGIN { exit !(a >= 0.998) }'
}

# A frame with nothing on it — the launch screen, a window before its first
# draw — is one flat colour under the status bar. Measured on 26 real
# frames with the status bar and home indicator cropped away: the flattest
# real one (the light Marks list) spreads 12 grey levels, a blank one under
# 1. Blank frames are never "stable", and never kept.
frame_is_blank() { # <png>
    local spread
    spread="$(ffmpeg -nostdin -v error -i "$1" -vf "crop=iw:ih*0.91:0:ih*0.06,scale=160:-1,format=gray" -f rawvideo - \
        | python3 -I -c 'import sys; d=sys.stdin.buffer.read(); n=len(d) or 1; m=sum(d)/n; print(int((sum((b-m)**2 for b in d)/n)**0.5))')"
    (( ${spread:-0} < 3 ))
}

# Wait for the launch to settle, then keep looking every 2 s until three
# consecutive frames match (or MAX_WAIT runs out), and keep that frame. A
# fixed sleep shot black frames and half-loaded charts on macmini; two
# matching frames once caught a launcher before its running timer loaded.
# Returns 1 when the frame never stopped changing or stayed blank.
capture_when_stable() { # <udid> <out.png>
    local udid="$1" out="$2" prev="" cur deadline matches=0
    sleep "$SETTLE"
    deadline=$(( $(date +%s) + MAX_WAIT ))
    while :; do
        cur="$(mktemp -t mtshot)"; mv "$cur" "$cur.png"; cur="$cur.png"
        xcrun simctl io "$udid" screenshot --type=png "$cur" >/dev/null 2>&1
        if ! frame_is_blank "$cur" && [[ -n "$prev" ]] && frames_match "$prev" "$cur"; then
            matches=$((matches + 1))
            if (( matches >= 2 )); then
                mv "$cur" "$out"; chmod 644 "$out"; rm -f "$prev"   # mktemp made it 0600
                return 0
            fi
        else
            matches=0
        fi
        [[ -n "$prev" ]] && rm -f "$prev"
        prev="$cur"
        if (( $(date +%s) >= deadline )); then
            mv "$prev" "$out"; chmod 644 "$out"
            if frame_is_blank "$out"; then
                echo "    blank frame after ${MAX_WAIT}s" >&2
            else
                echo "    frame still changing after ${MAX_WAIT}s — kept the last one" >&2
            fi
            return 1
        fi
        sleep 2
    done
}

# The first launch after an install is the slow one on macmini (caches,
# shader pipelines, the first seed write), and once came up without its
# environment. Launch, wait until something is on screen, and quit — the
# shots start from a warm app.
warm_up() { # <udid>
    local udid="$1" cur deadline
    env SIMCTL_CHILD_MOMENTTALLY_DEMO=1 SIMCTL_CHILD_MOMENTTALLY_DEMO_ONBOARDED=1 \
        xcrun simctl launch "$udid" "$BUNDLE" >/dev/null
    deadline=$(( $(date +%s) + 60 ))
    cur="$(mktemp -t mtshot)"; mv "$cur" "$cur.png"; cur="$cur.png"
    while (( $(date +%s) < deadline )); do
        sleep 3
        xcrun simctl io "$udid" screenshot --type=png "$cur" >/dev/null 2>&1
        frame_is_blank "$cur" || break
    done
    rm -f "$cur"
    sleep 3
    xcrun simctl terminate "$udid" "$BUNDLE" >/dev/null 2>&1 || true
    sleep 2
}

shutdown_all_but() { # <udid> — keep memory for the one device we drive
    xcrun simctl list devices booted -j | jq -r '.devices[][] | .udid' \
    | while read -r other; do [[ "$other" == "$1" ]] || xcrun simctl shutdown "$other" >/dev/null 2>&1 || true; done
}

png_size() { python3 -I -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print("%dx%d" % struct.unpack(">II", d[16:24]))' "$1"; }

# The orientation a shot wants on a device: its own, else the device's
# default in shots.yaml, else portrait.
shot_orientation() { # <id> <device key>
    jq -r --arg id "$1" --arg d "$2" \
        '(.shots[] | select(.id == $id) | .orientation) // .devices[$d].orientation // "portrait"' <<<"$SHOTS_JSON"
}

# The orientation the device is in, read off one frame.
frame_orientation() { # <udid> -> portrait|landscape
    local f size
    f="$(mktemp -t mtshot)"; mv "$f" "$f.png"; f="$f.png"
    xcrun simctl io "$1" screenshot --type=png "$f" >/dev/null 2>&1
    size="$(png_size "$f")"; rm -f "$f"
    if (( ${size%x*} < ${size#*x} )); then echo portrait; else echo landscape; fi
}

# Show the device in DeviceHub, once per device. The app stays open for the
# rest of the batch: quitting it shuts every device down.
HUB_STARTED=""
hub_attach() { # <udid> <simulator name>
    [[ -d "$DEVICE_HUB" ]] || { echo "    no DeviceHub.app at $DEVICE_HUB (MT_DEVICE_HUB)" >&2; return 1; }
    pgrep -x DeviceHub >/dev/null || HUB_STARTED=1
    open -a "$DEVICE_HUB" --args -CurrentDeviceUDID "$1" || return 1
    local deadline=$(( $(date +%s) + 30 ))
    while (( $(date +%s) < deadline )); do
        sleep 1
        osascript -e "tell application \"System Events\" to tell process \"DeviceHub\" to exists (first window whose name begins with \"$2\")" 2>/dev/null | grep -q true && return 0
    done
    echo "    DeviceHub shows no window for $2" >&2
    return 1
}

# Turn the device: the shot's window to the front, then the Orientation
# submenu. Confirmed off a frame, since the menu click returns before the
# device has turned — and picked again when the frame has not turned
# after 10 s: right after DeviceHub attaches, its window is up before the
# device is wired to the Device menu, and the first click lands on a menu
# that moves nothing (2026-12-29: one click, 20 s, no turn; the same
# click by hand a minute later turned the device in under 2 s).
set_orientation() { # <udid> <simulator name> <portrait|landscape>
    local udid="$1" name="$2" want="$3" item="Portrait" attempt
    [[ "$want" == landscape ]] && item="Landscape Left"
    hub_attach "$udid" "$name" || return 1
    for attempt in 1 2 3; do
        pick_orientation "$name" "$item" || return 1
        wait_for_orientation "$udid" "$want" 10 && return 0
        (( attempt < 3 )) && echo "    the frame is still not $want 10 s after the menu pick — picking again" >&2
    done
    echo "    the frame is still not $want after three menu picks" >&2
    return 1
}

pick_orientation() { # <simulator name> <menu item>
    local name="$1" item="$2"
    osascript >/dev/null 2>&1 <<APPLESCRIPT || { echo "    could not pick Device › Orientation › $item in DeviceHub (Accessibility grant? GUI session?)" >&2; return 1; }
tell application "System Events" to tell process "DeviceHub"
    -- The Device menu acts on the key device window: DeviceHub must be
    -- frontmost and the window focused, or the click lands and turns
    -- nothing (an AXRaise alone is not enough).
    set frontmost to true
    set focused of (first window whose name begins with "$name") to true
    delay 0.5
    click menu item "$item" of menu 1 of menu item "Orientation" of menu "Device" of menu bar 1
end tell
APPLESCRIPT
}

wait_for_orientation() { # <udid> <portrait|landscape> <seconds>
    local udid="$1" want="$2" deadline=$(( $(date +%s) + $3 ))
    while (( $(date +%s) < deadline )); do
        sleep 2
        # The framebuffer turns before the rotation animation ends; give
        # SpringBoard a beat so the first launch is not shot mid-turn.
        [[ "$(frame_orientation "$udid")" == "$want" ]] && { sleep 2; return 0; }
    done
    return 1
}

taken=0
for device in "${DEVICES[@]}"; do
    name="$(jq -r --arg d "$device" '.devices[$d].simulator // empty' <<<"$SHOTS_JSON")"
    [[ -n "$name" ]] || { echo "error: devices.$device is not in shots.yaml" >&2; exit 1; }
    if [[ -n "$DRY" ]]; then
        echo "==> $device: $name"
        for theme in "${THEMES[@]}"; do
            while read -r id; do
                jq -e --arg id "$id" --arg d "$device" '.shots[] | select(.id == $id) | .devices | index($d)' <<<"$SHOTS_JSON" >/dev/null || continue
                suffix=""; [[ "$theme" == light ]] && suffix="-light"
                envs="$(jq -r --arg id "$id" '.shots[] | select(.id == $id) | .env // {} | to_entries | map("\(.key)=\(.value)") | join(" ")' <<<"$SHOTS_JSON")"
                echo "  $theme  $id  $(shot_orientation "$id" "$device")  [$envs]  → captures/raw/ios/$device/${id#ios-}$suffix.png"
            done < <(shot_ids)
        done
        continue
    fi
    udid="$(udid_for "$name")"
    echo "==> $device: $name ($udid)"
    shutdown_all_but "$udid"
    xcrun simctl boot "$udid" >/dev/null 2>&1 || true
    xcrun simctl bootstatus "$udid" -b >/dev/null
    xcrun simctl install "$udid" "$APP"
    warm_up "$udid"
    # Apple's marketing status bar: 9:41, full signal, full battery.
    xcrun simctl status_bar "$udid" override --time "9:41" \
        --dataNetwork wifi --wifiMode active --wifiBars 3 \
        --cellularMode active --cellularBars 4 --operatorName "" \
        --batteryState charged --batteryLevel 100
    mkdir -p "$RAW/$device"
    current="$(frame_orientation "$udid")"   # a fresh boot is portrait; a kept one may not be
    turn_failed=""
    for theme in "${THEMES[@]}"; do
        xcrun simctl ui "$udid" appearance "$theme"
        suffix=""; [[ "$theme" == light ]] && suffix="-light"
        # Portrait shots, then landscape: one turn per theme at most, made
        # only when a shot needs it. A failed turn is reported once; the
        # per-frame warning below still marks what came out wrong.
        for orientation in portrait landscape; do
        while read -r id; do
            # Only shots that list this device, in this pass's orientation.
            jq -e --arg id "$id" --arg d "$device" '.shots[] | select(.id == $id) | .devices | index($d)' <<<"$SHOTS_JSON" >/dev/null || continue
            [[ "$(shot_orientation "$id" "$device")" == "$orientation" ]] || continue
            if [[ "$current" != "$orientation" && -z "$turn_failed" ]]; then
                if set_orientation "$udid" "$name" "$orientation"; then
                    current="$orientation"
                else
                    turn_failed=1
                    echo "    shooting $device in $current — turn it by hand (DeviceHub › Device › Orientation) and re-take" >&2
                fi
            fi
            # The launch environment: the demo pair plus the shot's env, as
            # SIMCTL_CHILD_* so simctl passes them into the app's process.
            env_args=(SIMCTL_CHILD_MOMENTTALLY_DEMO=1 SIMCTL_CHILD_MOMENTTALLY_DEMO_ONBOARDED=1)
            while IFS='=' read -r k v; do
                [[ -n "$k" ]] && env_args+=("SIMCTL_CHILD_$k=$v")
            done < <(jq -r --arg id "$id" '.shots[] | select(.id == $id) | .env // {} | to_entries[] | "\(.key)=\(.value)"' <<<"$SHOTS_JSON")
            out="$RAW/$device/${id#ios-}$suffix.png"
            # One retry: a launch that never settles or stays blank gets a
            # second launch before the frame is reported.
            for attempt in 1 2; do
                env "${env_args[@]}" xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE" >/dev/null
                capture_when_stable "$udid" "$out" && break
                (( attempt == 1 )) && echo "    retrying $id" >&2
            done
            size="$(png_size "$out")"
            echo "  $theme  $id  $size  → ${out#$ROOT/}"
            if [[ "$orientation" == landscape && "${size%x*}" -lt "${size#*x}" ]]; then
                echo "    warning: $id wants landscape but the frame is portrait — turn the simulator (DeviceHub › Device › Orientation) and re-take" >&2
            elif [[ "$orientation" == portrait && "${size%x*}" -gt "${size#*x}" ]]; then
                echo "    warning: $id wants portrait but the frame is landscape — turn the simulator back and re-take" >&2
            fi
            taken=$((taken + 1))
        done < <(shot_ids)
        done
    done
    xcrun simctl terminate "$udid" "$BUNDLE" >/dev/null 2>&1 || true
    xcrun simctl status_bar "$udid" clear >/dev/null 2>&1 || true
    if [[ -n "${MT_KEEP_BOOTED:-}" ]]; then
        # A kept device goes back to portrait, so the next batch (or a
        # Bitrig session) finds it as it expects.
        [[ "$current" == portrait ]] || set_orientation "$udid" "$name" portrait || true
    else
        xcrun simctl shutdown "$udid" >/dev/null
    fi
done
if [[ -n "$HUB_STARTED" ]]; then
    if [[ -n "${MT_KEEP_BOOTED:-}" ]]; then
        echo "    DeviceHub stays open (quitting it shuts the kept devices down)"
    else
        osascript -e 'tell application id "com.apple.dt.Devices" to quit' >/dev/null 2>&1 || true
    fi
fi
echo "==> $taken stills in $RAW"
