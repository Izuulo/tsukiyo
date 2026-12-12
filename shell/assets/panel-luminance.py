#!/usr/bin/env python3
# Izuulo/caelestia: how bright a wallpaper is where the shell's panels open over it, for dark glass
# (shell/utils/scripts/glass.js). Prints one number, 0-1: the brightest area's 75th percentile grey, so a patch of white
# cloud behind the dashboard counts even when the area's average is middling.
#   panel-luminance.py WALLPAPER
import subprocess
import sys

W, H = 320, 180  # the wallpaper filled to 16:9, like the screen
AREAS = {  # x, y, w, h as fractions of the screen
    "dashboard": (0.37, 0.0, 0.27, 0.38),
    "launcher and wallpaper strip": (0.07, 0.76, 0.86, 0.24),
    "sidebar": (0.83, 0.0, 0.17, 1.0),
}

raw = subprocess.run(
    ["magick", sys.argv[1], "-resize", f"{W}x{H}^", "-gravity", "center", "-extent", f"{W}x{H}",
     "-colorspace", "gray", "-depth", "8", "gray:-"],
    capture_output=True, check=True).stdout
if len(raw) != W * H:
    sys.exit(f"unexpected image size from magick: {len(raw)} bytes")

brightest = 0.0
for x, y, w, h in AREAS.values():
    px = sorted(raw[r * W + c] for r in range(int(y * H), int((y + h) * H)) for c in range(int(x * W), int((x + w) * W)))
    brightest = max(brightest, px[int(len(px) * 0.75)] / 255)
print(f"{brightest:.3f}")
