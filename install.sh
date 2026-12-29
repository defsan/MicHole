#!/bin/bash
set -eu
cd "$(dirname "$0")"
./build.sh
dest="$HOME/Applications/MicHole.app"
mkdir -p "$HOME/Applications"
if pgrep -x MicHole >/dev/null; then
    osascript -e 'tell application id "io.github.defsan.MicHole" to quit'
    for i in {1..30}; do pgrep -x MicHole >/dev/null || break; sleep .1; done
    if pgrep -x MicHole >/dev/null; then echo "Quit MicHole and retry."; exit 1; fi
fi
ditto work/MicHole.app "$dest"
codesign --verify --strict "$dest"
open "$dest" --args "$@"
