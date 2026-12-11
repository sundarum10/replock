#!/usr/bin/env bash
# Selects the newest stable Xcode installed on the runner (needs Xcode 26 or later for the iOS 26 SDK).
set -euo pipefail
latest=$(ls -d /Applications/Xcode_*.app 2>/dev/null | grep -vi -e beta -e rc | sort -V | tail -1 || true)
if [[ -z "${latest}" ]]; then
  latest=$(ls -d /Applications/Xcode*.app | sort -V | tail -1)
fi
echo "Selecting ${latest}"
sudo xcode-select -s "${latest}/Contents/Developer"
xcodebuild -version
major=$(xcodebuild -version | awk 'NR==1 {split($2, v, "."); print v[1]}')
if (( major < 26 )); then
  echo "::error::Xcode ${major} is too old. RepLock needs Xcode 26 or later."
  exit 1
fi
