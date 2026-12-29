#!/usr/bin/env bash
# Process raw captures (captures/raw/) into distributable renditions in
# captures/out/, per the outputs table in captures/shots.yaml. Idempotent —
# every present raw file is (re)processed; missing ones are listed and
# skipped so partial re-capture batches work.
#
# Deps: brew install yq jq ffmpeg webp
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHOTS="$ROOT/captures/shots.yaml"
RAW="$ROOT/captures/raw"
OUT="$ROOT/captures/out"

for tool in yq jq ffmpeg; do
    command -v "$tool" >/dev/null \
        || { echo "error: '$tool' not found (brew install yq jq ffmpeg webp)" >&2; exit 1; }
done
# cwebp is checked when a webp rendition comes up: an iOS-only batch (#425)
# has none, and the iOS capture host need not carry it.
[[ -d "$RAW" ]] || { echo "error: $RAW does not exist — capture first (/capture skill)" >&2; exit 1; }
mkdir -p "$OUT"

# shots.yaml as JSON. Two tools answer to `yq`: mikefarah's (brew) takes
# `-o=json`, kislyuk's (pip) is a jq front end and takes jq's flags.
shots_json() {
    if yq --version 2>&1 | grep -q mikefarah; then yq -o=json '.' "$SHOTS"; else yq -c '.' "$SHOTS"; fi
}

# One |-delimited line per output:
# id|platform|kind|to|device|path|format|width|fps|theme.
# NOT @tsv: tab is IFS whitespace, so `read` collapses runs of tabs and an
# empty width/fps would shift `theme` into the wrong variable (shipped dark
# captures as -light renditions until 2026-08-24). A non-whitespace IFS
# preserves empty fields.
outputs() {
    shots_json | jq -r '
        .shots[] | . as $s | .outputs[] |
        [$s.id, ($s.platform // "mac"), $s.kind, .to, (.device // ""), .path, .format,
         (.width // "" | tostring), (.fps // "" | tostring), (.theme // "")] | join("|")'
}

missing=()
while IFS='|' read -r id platform kind to device path format width fps theme; do
    ext=png; [[ "$kind" == recording ]] && ext=mov
    # theme: light renditions come from the <id>-light raw; default is dark.
    if [[ "$platform" == ios ]]; then
        # iOS raws (#425) come off captures/drivers/ios-stills.sh, one per
        # device, named without the manifest's ios- prefix.
        raw="$RAW/ios/$device/${id#ios-}${theme:+-$theme}.$ext"
    else
        raw="$RAW/$id${theme:+-$theme}.$ext"
    fi
    if [[ ! -f "$raw" ]]; then
        missing+=("${raw#$RAW/}")
        continue
    fi
    # Staged filenames are destination-prefixed: readme label-review.png and
    # appstore label-review.png are different renditions of the same shot.
    # iOS renditions carry the device too, so the iPhone and iPad launcher
    # don't collide with each other or with the Mac's. export-captures.sh
    # rebuilds the same names — keep the two rules identical.
    if [[ "$platform" == ios ]]; then
        dst="$OUT/$to-ios-$device-$(basename "$path")"
        # Raw device pixels are the rendition: the storyboard panels are
        # composed around them in Paper, and App Store Connect rejects a
        # resized capture.
        cp "$raw" "$dst"
        echo "  $id ($device) → $(basename "$dst")"
        continue
    fi
    dst="$OUT/$to-$(basename "$path")"
    if [[ "$to" == appstore ]]; then
        # Mac App Store screenshots must be exactly 16:10 (2880×1800 here),
        # flattened RGB. Fit the capture into a 90% box and overlay it — alpha
        # intact, so the window shadow lands softly — on a canvas matching the
        # rendition's theme: charcoal for dark, the website's light surface
        # grey for theme:light.
        canvas=0x17151a; [[ "$theme" == light ]] && canvas=0xf5f5f7
        ffmpeg -nostdin -v error -y \
            -f lavfi -i "color=c=$canvas:s=2880x1800" -i "$raw" \
            -filter_complex "[1]scale=2592:1620:force_original_aspect_ratio=decrease:flags=lanczos[fg];[0][fg]overlay=(W-w)/2:(H-h)/2:format=auto,format=rgb24" \
            -frames:v 1 -update 1 "$dst"
        echo "  $id → $(basename "$dst")"
        continue
    fi
    case "$format" in
        png)
            cp "$raw" "$dst" ;;
        webp)
            command -v cwebp >/dev/null || { echo "error: 'cwebp' not found (brew install webp)" >&2; exit 1; }
            cwebp -quiet -q 90 -metadata none "$raw" -o "$dst" ;;
        gif)
            # Two-pass palette for legible UI text at GIF's 256 colors.
            # -nostdin: ffmpeg must not eat the while-loop's input stream.
            ffmpeg -nostdin -v error -y -i "$raw" \
                -vf "fps=${fps:-12},scale=${width:?gif needs width}:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" \
                "$dst" ;;
        mp4)
            # -2: keep height even for yuv420p; -an: captures carry no audio.
            ffmpeg -nostdin -v error -y -i "$raw" \
                -vf "scale=${width:?mp4 needs width}:-2:flags=lanczos" \
                -c:v libx264 -crf 20 -preset slow -pix_fmt yuv420p \
                -movflags +faststart -an "$dst" ;;
        *)  echo "error: unknown format '$format' for shot '$id'" >&2; exit 1 ;;
    esac
    echo "  $id → $(basename "$dst")"
done < <(outputs)

if (( ${#missing[@]} )); then
    printf 'skipped (no raw capture): %s\n' "$(printf '%s ' "${missing[@]}" | tr ' ' '\n' | sort -u | paste -sd' ' -)" >&2
fi
echo "==> renditions in $OUT"
