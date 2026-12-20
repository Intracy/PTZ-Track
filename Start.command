#!/bin/bash
cd "$(dirname "$0")" || exit 1
binary="PTZ-Track.app/Contents/MacOS/PTZTrack"
if [[ -x "$binary" ]] && [[ -z "$(find Sources Info.plist build.sh -newer "$binary" -print -quit)" ]]; then
    open "PTZ-Track.app" && exit 0
fi
if ! bash build.sh run; then
    read -r -p "Start fehlgeschlagen. Zum Schließen Eingabetaste drücken. "
    exit 1
fi
