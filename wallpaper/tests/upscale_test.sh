#!/usr/bin/env sh
# scripts/upscale --check: the factor and size it picks, and what it refuses (nothing is upscaled here)
UP="$(cd "$(dirname "$0")/.." && pwd)/scripts/upscale"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail=0
expect() { # file, expected output (stdout, or "!" + stderr)
  out="$("$UP" --check "$1" 2>"$T/err")" || out="!$(cat "$T/err")"
  [ "$out" = "$2" ] || { echo "FAIL upscale --check $(basename "$1"): got '$out', want '$2'"; fail=1; }
}
magick -size 640x360 xc:gray "$T/small.webp"
magick -size 1920x1080 xc:gray "$T/hd.jpg"
magick -size 1440x2560 xc:gray "$T/tall.png"
magick -size 3000x2200 xc:gray "$T/big.webp"
magick -size 64x64 xc:red -size 64x64 xc:blue "$T/anim.gif"
printf x > "$T/clip.mp4"
expect "$T/small.webp" "4 640x360 2560x1440"
expect "$T/hd.jpg" "3 1920x1080 5760x3240"
expect "$T/tall.png" "2 1440x2560 2880x5120"
expect "$T/big.webp" "!Already 3000×2200"
expect "$T/anim.gif" "!Only pictures (webp, png, jpg) can be upscaled"
expect "$T/clip.mp4" "!Only pictures (webp, png, jpg) can be upscaled"
expect "$T/missing.png" "!Not a file: $T/missing.png"
[ "$fail" = 0 ] && echo OK
exit $fail
