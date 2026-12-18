#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash scripts/build-app.sh --versioned
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
open "$PWD/dist/$version/RunDeck.app"
