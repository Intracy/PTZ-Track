#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
mkdir -p .build
if ! pkg-config --exists libavformat libavcodec libavutil libswscale; then
    echo "FFmpeg oder pkg-config fehlt. Mit Homebrew installieren: brew install ffmpeg pkgconf" >&2
    exit 1
fi
build() {
    clang -O2 -Wall -Wextra -Wno-unused-parameter -fobjc-arc -ISources -mmacosx-version-min=13.0 \
      Sources/Tracking.c Sources/Feed.m "$@" -framework Cocoa -framework Vision -framework QuartzCore \
      $(pkg-config --cflags --libs libavformat libavcodec libavutil libswscale)
}
if [[ "${1:-}" = auto-test ]]; then
    build Tests/AutoPTZ.m Sources/Regie.m Sources/Discovery.m Sources/ContinuousMotor.m Sources/VISCA.c -o .build/auto-test
    exit 0
fi
if [[ "${1:-}" = decode ]]; then
    build Tests/Decode.m -o .build/decode
    exit 0
fi
if [[ "${1:-}" = probe ]]; then
    build Tests/Probe.m -o .build/probe
    exit 0
fi
app="PTZ-Track.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
build Sources/Main.m Sources/Regie.m Sources/Discovery.m Sources/ContinuousMotor.m Sources/SonyHTTP.m Sources/VISCA.c -lcurl -o "$app/Contents/MacOS/PTZTrack"
codesign --force --sign - "$app"
if [[ "${1:-}" = run ]]; then open "$app"; fi
