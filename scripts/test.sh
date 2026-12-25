#!/bin/bash
# Runs the tests. With only the Command Line Tools installed, SwiftPM needs help finding Testing.
set -euo pipefail
cd "$(dirname "$0")/.."

DEV="$(xcode-select -p)"
FLAGS=()
if [[ "$DEV" == *CommandLineTools* ]]; then
  FW="$DEV/Library/Developer/Frameworks"
  LIB="$DEV/Library/Developer/usr/lib"
  FLAGS=(-Xswiftc -F -Xswiftc "$FW" -Xlinker -F -Xlinker "$FW"
         -Xlinker -rpath -Xlinker "$FW" -Xlinker -rpath -Xlinker "$LIB")
fi
exec swift test ${FLAGS[@]+"${FLAGS[@]}"} "$@"
