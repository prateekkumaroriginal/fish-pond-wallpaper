#!/bin/bash
# ./make.sh <scene>    scene: any of scenes/ (orbit, pond, foxglove, cloudsound, and the wallpaper lab's reef, wood,
#                      tunnel, volcano, planet, rain, lake, dragon and pipe)
#
# Renders one wallpaper scene to the video macOS will play on the lock screen in an aerial's place:
# 3840x2160, 240 fps (each frame four times), HEVC Main 10, video range, with temporal layers, a 90 s
# seamless loop. It takes about 20 minutes, most of it the render (headless Chrome, about 6 frames a second).
#
#   1. prepare.mjs   a patched copy of the scene's page (full 4K buffer, no UI, a fixed clock)
#   2. render.mjs    93 s at 60 fps after a warm-up, as a 4K intermediate
#   3. ffmpeg        the loop: seconds 3-93, with seconds 0-3 cross-faded over its last 3 s, so its last
#                    frame runs into its first; a scene can have it begin later in the loop ("open")
#   4. enc           the 240 fps layered encode (enc.swift)
#
# The result goes to ~/Library/Application Support/Fish Pond Wallpaper/Lock Videos/<scene>.mov.
# WARMUP=<seconds> (default: the scene's own start, or 30) and the scene's own variables (FOXGLOVE_SUN, POND_HOUR,
# LAB_HOUR, LAB_QUALITY, SOURCE) change the render. scout.mjs finds a lab scene's start. KEEP=1 keeps the
# intermediates in build/, and DEST=<folder> puts the result elsewhere, to look at first.
set -euo pipefail
scene=${1:?usage: make.sh <scene>}
here=$(cd "$(dirname "$0")" && pwd)
[ -f "$here/scenes/$scene.mjs" ] || { echo "no scene $scene in $here/scenes" >&2; exit 2; }
build="$here/build"
dest="${DEST:-$HOME/Library/Application Support/Fish Pond Wallpaper/Lock Videos}"
mkdir -p "$build" "$dest"
command -v ffmpeg >/dev/null || { echo "ffmpeg is needed (brew install ffmpeg)" >&2; exit 1; }

[ -d "$here/node_modules/puppeteer-core" ] || (cd "$here" && npm install --no-audit --no-fund)
if [ ! -x "$build/enc" ] || [ "$here/enc.swift" -nt "$build/enc" ]; then
  swiftc -O "$here/enc.swift" -o "$build/enc"
fi

page="$build/$scene.html" raw="$build/$scene-raw.mov" loop="$build/$scene-loop.mov" final="$build/$scene.mov"
node "$here/prepare.mjs" "$scene" "$page"
start=$(node -e 'import(process.argv[1]).then(m => console.log(m.default.start ?? 30))' "$here/scenes/$scene.mjs")
node "$here/render.mjs" "$page" "$raw" 93 "${WARMUP:-$start}"

# The loop in order, cut where the scene wants to open: from there to the join, the join, then the rest.
open=$(node -e 'import(process.argv[1]).then(m => console.log(m.default.open ?? 0))' "$here/scenes/$scene.mjs")
join="[1:v]trim=0:3,setpts=PTS-STARTPTS[tail];[2:v]trim=0:3,setpts=PTS-STARTPTS[head];[tail][head]xfade=transition=fade:duration=3:offset=0[join]"
inputs=(-ss $((3 + open)) -t $((87 - open)) -i "$raw" -ss 90 -t 3 -i "$raw" -t 3 -i "$raw") parts="[0:v][join]" count=2
if [ "$open" != 0 ]; then inputs+=(-ss 3 -t "$open" -i "$raw"); parts+="[3:v]"; count=3; fi
ffmpeg -y -loglevel error "${inputs[@]}" -filter_complex "$join;${parts}concat=n=$count:v=1:a=0,format=p010le[v]" \
  -map "[v]" -r 60 -c:v hevc_videotoolbox -profile:v main10 -b:v 16M -tag:v hvc1 \
  -color_primaries bt709 -color_trc bt709 -colorspace bt709 "$loop"
"$build/enc" "$loop" "$final" 5 b

mv -f "$final" "$dest/$scene.mov"
[ "${KEEP:-0}" = 1 ] || rm -f "$raw" "$loop"
ffprobe -v error -count_packets -select_streams v:0 \
  -show_entries stream=width,height,r_frame_rate,nb_read_packets,profile,pix_fmt,color_range:format=duration \
  -of compact "$dest/$scene.mov"
echo "wrote $dest/$scene.mov"
