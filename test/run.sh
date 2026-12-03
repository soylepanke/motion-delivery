#!/usr/bin/env bash
# Runs every script on synthetic videos and checks the results with ffprobe.
#   test/run.sh            (from the repository root)
# Sources are made with ffmpeg's lavfi test patterns, so no video files are stored.

set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PWD/bin:$PATH"

T="test/out"
rm -rf "$T"
mkdir -p "$T/src"

pass=0
fail=0
ok() { pass=$((pass + 1)); printf '  ✓ %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  ✗ %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
v() { ffprobe -v error -select_streams v:0 -show_entries "stream=$2" -of default=nw=1:nk=1 "$1" | head -n1; }
fmt() { ffprobe -v error -show_entries "format=$2" -of default=nw=1:nk=1 "$1" | head -n1; }
audio_streams() { ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$1" | wc -l | tr -d ' '; }
tag() { ffprobe -v error -select_streams v:0 -show_entries "stream_tags=$2" -of default=nw=1:nk=1 "$1" | head -n1; }
moov_first() { { ffmpeg -v trace -i "$1" 2>&1 || true; } | grep -oE "type:'(moov|mdat)'" | head -n1 | grep -q moov; }
# average alpha (0-255) of frame 20, decoded with the given decoder options
alpha_mean() { ffmpeg -v error $2 -i "$1" -vf "select=eq(n\\,20),format=rgba,alphaextract" -frames:v 1 -f rawvideo -pix_fmt gray - | od -An -v -tu1 | awk '{ for (i = 1; i <= NF; i++) { s += $i; n++ } } END { printf "%.1f", s / n }'; }
near() { awk -v a="$1" -v b="$2" -v t="$3" 'BEGIN { d = a - b; if (d < 0) d = -d; exit !(d <= t) }'; }

echo "Making test sources…"
ffmpeg -v error -y -f lavfi -i "testsrc2=size=1280x720:rate=30:duration=3" \
  -f lavfi -i "sine=frequency=440:duration=3" -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest "$T/src/plain.mp4"
# a moving circle on a transparent background, as ProRes 4444
ffmpeg -v error -y -f lavfi -i "testsrc2=size=640x360:rate=30:duration=2" \
  -f lavfi -i "color=c=black:size=640x360:rate=30:duration=2" \
  -filter_complex "[1:v]format=gray,geq=lum='if(lt(hypot(X-(W/2+120*sin(T*3)),Y-H/2),110),255,0)'[mask];[0:v][mask]alphamerge,format=yuva444p10le" \
  -c:v prores_ks -profile:v 4 -pix_fmt yuva444p10le "$T/src/alpha.mov"
ffmpeg -v error -y -i "$T/src/alpha.mov" -pix_fmt rgba "$T/src/seq_%04d.png"
ok "sources ready"

echo "md-hero"
md-hero "$T/src/plain.mp4" --width 960 --fps 24 --out "$T/hero" 2>/dev/null
check "mp4 is h264" '[ "$(v "$T/hero/plain.mp4" codec_name)" = h264 ]'
check "mp4 has no audio" '[ "$(audio_streams "$T/hero/plain.mp4")" = 0 ]'
check "mp4 is 960 wide" '[ "$(v "$T/hero/plain.mp4" width)" = 960 ]'
check "mp4 is yuv420p" '[ "$(v "$T/hero/plain.mp4" pix_fmt)" = yuv420p ]'
check "mp4 has faststart (moov before mdat)" 'moov_first "$T/hero/plain.mp4"'
check "mp4 at 24 fps" '[ "$(v "$T/hero/plain.mp4" r_frame_rate)" = 24/1 ]'
check "webm is vp9" '[ "$(v "$T/hero/plain.webm" codec_name)" = vp9 ]'
check "webm has no audio" '[ "$(audio_streams "$T/hero/plain.webm")" = 0 ]'
check "poster exists" '[ "$(v "$T/hero/plain-poster.jpg" width)" = 960 ]'
if ffmpeg -hide_banner -encoders 2>/dev/null | grep -q libsvtav1; then
  md-hero "$T/src/plain.mp4" --av1 --out "$T/hero-av1" 2>/dev/null
  check "--av1 makes an av1 webm" '[ "$(v "$T/hero-av1/plain.webm" codec_name)" = av1 ]'
else
  echo "  - skipped --av1 (no libsvtav1 in this ffmpeg)"
fi

echo "md-gif"
md-gif "$T/src/plain.mp4" --width 320 --fps 10 --out "$T/gif/plain.gif" 2>/dev/null
check "gif is gif" '[ "$(v "$T/gif/plain.gif" codec_name)" = gif ]'
check "gif is 320 wide" '[ "$(v "$T/gif/plain.gif" width)" = 320 ]'
check "gif lasts about 3 s" 'near "$(fmt "$T/gif/plain.gif" duration)" 3 0.2'
md-gif "$T/src/alpha.mov" --width 320 --out "$T/gif/alpha.gif" 2>/dev/null
check "transparent gif keeps a palette with alpha" '[ "$(v "$T/gif/alpha.gif" pix_fmt)" = bgra ] || [ "$(v "$T/gif/alpha.gif" pix_fmt)" = pal8 ]'

echo "md-webp"
if command -v img2webp >/dev/null 2>&1 || ffmpeg -hide_banner -encoders 2>/dev/null | grep -q libwebp_anim; then
  md-webp "$T/src/plain.mp4" --width 320 --fps 10 --out "$T/webp/plain.webp" 2>/dev/null
  check "webp file starts with RIFF....WEBP" '[ "$(head -c 4 "$T/webp/plain.webp")" = RIFF ] && [ "$(dd if="$T/webp/plain.webp" bs=1 skip=8 count=4 2>/dev/null)" = WEBP ]'
  check "webp is animated (ANIM chunk)" 'grep -q ANIM "$T/webp/plain.webp"'
else
  echo "  - skipped (no img2webp and no libwebp_anim)"
fi

echo "md-sheet"
# A black clip makes the white label the only non-black pixels in each tile.
ffmpeg -v error -y -f lavfi -i "color=black:s=160x90:r=4:d=3" "$T/src/black clip.mp4"
md-sheet "$T/src/black clip.mp4" --out "$T/sheet/review.png"
check "contact sheet is a single 4 by 3 grid" '[ "$(v "$T/sheet/review.png" width)x$(v "$T/sheet/review.png" height)" = 1280x540 ]'
sheet_label() {
  ffmpeg -v error -i "$T/sheet/review.png" -vf "crop=160:32:$1:$2,format=gray" -f rawvideo - |
    od -An -v -tu1 | awk '{for (i=1; i<=NF; i++) if ($i > 180) white++} END {exit !white}'
}
check "first and last cells have timestamp text" 'sheet_label 0 148 && sheet_label 960 508'

echo "md-vid2seq"
md-vid2seq "$T/src/plain.mp4" --format jpg --fps 10 --from 1 --to 2 --out "$T/seq" 2>/dev/null
check "1 s at 10 fps gives 10 frames" '[ "$(ls "$T/seq" | wc -l | tr -d " ")" = 10 ]'
md-vid2seq "$T/src/alpha.mov" --out "$T/seq-alpha" 2>/dev/null
check "png frames keep alpha" '[ "$(v "$T/seq-alpha/frame_0001.png" pix_fmt)" = rgba ]'

echo "md-seq2vid"
md-seq2vid "$T/src/seq_%04d.png" --fps 30 --out "$T/seq2vid/alpha.mov" 2>/dev/null
check "png sequence with alpha becomes prores 4444" '[ "$(v "$T/seq2vid/alpha.mov" codec_name)" = prores ] && case "$(v "$T/seq2vid/alpha.mov" pix_fmt)" in yuva*) true ;; *) false ;; esac'
check "60 frames at 30 fps last 2 s" 'near "$(fmt "$T/seq2vid/alpha.mov" duration)" 2 0.05'
md-seq2vid "$T/seq/*.jpg" --fps 10 --out "$T/seq2vid/plain.mp4" 2>/dev/null
check "jpg glob becomes h264" '[ "$(v "$T/seq2vid/plain.mp4" codec_name)" = h264 ]'

echo "md-alpha"
md-alpha "$T/src/alpha.mov" --out "$T/alpha" 2>/dev/null
check "webm is vp9" '[ "$(v "$T/alpha/alpha.webm" codec_name)" = vp9 ]'
check "webm carries alpha (alpha_mode tag)" '[ "$(tag "$T/alpha/alpha.webm" alpha_mode)" = 1 ]'
src_alpha="$(alpha_mean "$T/src/alpha.mov" "")"
check "webm alpha matches the source ($src_alpha)" 'near "$(alpha_mean "$T/alpha/alpha.webm" "-c:v libvpx-vp9")" "$src_alpha" 3'
check "html snippet written" 'grep -q "<video" "$T/alpha/alpha.html"'
if [ "$(uname)" = Darwin ] && ffmpeg -hide_banner -encoders 2>/dev/null | grep -q hevc_videotoolbox && [ -f "$T/alpha/alpha.mov" ]; then
  check "hevc with alpha (macOS)" '[ "$(v "$T/alpha/alpha.mov" codec_name)" = hevc ] && [ "$(v "$T/alpha/alpha.mov" codec_tag_string)" = hvc1 ]'
  check "hevc alpha layer matches the source" 'near "$(alpha_mean "$T/alpha/alpha.mov" "")" "$src_alpha" 3'
else
  echo "  - skipped HEVC with alpha (needs macOS with VideoToolbox)"
fi
md-alpha "$T/src/seq_%04d.png" --fps 30 --out "$T/alpha-seq" 2>/dev/null
check "png sequence input works" '[ "$(tag "$T/alpha-seq/seq.webm" alpha_mode)" = 1 ]'

echo "md-social"
for p in reels tiktok shorts youtube linkedin-square linkedin-landscape; do
  md-social "$T/src/plain.mp4" "$p" --out "$T/social" 2>/dev/null
  f="$T/social/plain-$p.mp4"
  check "$p: h264 + aac" '[ "$(v "$f" codec_name)" = h264 ] && [ "$(audio_streams "$f")" = 1 ]'
  check "$p: size matches the preset" '[ "$(v "$f" width)x$(v "$f" height)" = "$(awk -v p="$p" "\$1==p {print \$2\"x\"\$3}" presets/social.conf)" ]'
  check "$p: faststart" 'moov_first "$f"'
done

echo "help"
for s in bin/md-*; do
  check "$(basename "$s") --help" '"$s" --help | grep -q Usage'
done

echo
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
