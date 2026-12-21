#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
mkdir -p .build
clang -std=c11 -Wall -Wextra -Werror -ISources Tests/Rules.c Sources/Tracking.c -o .build/rules
.build/rules
clang -std=c11 -Wall -Wextra -Werror -ISources Tests/Composition.c Sources/Tracking.c -o .build/composition
.build/composition
clang -std=c11 -Wall -Wextra -Werror -ISources Tests/Zoom.c Sources/Tracking.c -o .build/zoom
.build/zoom
clang -fobjc-arc -Wall -ISources -framework Foundation Tests/Regie.m Sources/Regie.m -o .build/obs-test
.build/obs-test
clang -std=c11 -O2 -Wall -Wextra -Werror -ISources Tests/Head.c Sources/Tracking.c -o .build/head
.build/head
clang -fobjc-arc -Wall -ISources -framework Foundation Tests/Commands.m Sources/SonyHTTP.m -lcurl -o .build/commands
.build/commands
clang -std=gnu11 -Wall -Wextra -Werror -ISources Tests/WideVISCA.c Sources/VISCA.c -o .build/wide-visca
.build/wide-visca
bash build.sh auto-test
bash build.sh decode
for codec in libx264 libx265; do
    ffmpeg -y -nostdin -loglevel error -f lavfi -i testsrc2=size=640x360:rate=15 -t 1 -c:v "$codec" -threads 2 ".build/$codec.mp4" 2>".build/$codec.log" || { cat ".build/$codec.log"; exit 1; }
    .build/decode ".build/$codec.mp4"
done
.build/auto-test
bash build.sh probe
bash build.sh
codesign --verify --strict "PTZ-Track.app"
python3 -B -m unittest discover -s Simulator -v
