#!/bin/bash
set -euo pipefail
mkdir -p output/preview
echo "Simulator tools and runtimes"
xcrun simctl list runtimes
echo "Preparing iOS simulator build"
xcodebuild -quiet -project Wallet.xcodeproj -scheme Wallet -configuration Debug -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$PWD/output/sim" ARCHS=arm64 ONLY_ACTIVE_ARCH=YES build
python3 -u Checks/Simulator.py
