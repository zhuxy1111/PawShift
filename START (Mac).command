#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [ ! -x PawShift.app/Contents/MacOS/PawShift ]; then
  ./build.sh
fi
open PawShift.app
