#!/bin/bash
set -euo pipefail
mkdir -p output/preview
xcrun simctl list runtimes
runtime="$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print(sorted(x["identifier"] for x in json.load(sys.stdin)["runtimes"] if x["isAvailable"] and "iOS-27-" in x["identifier"])[0])')"
echo "$runtime"
udid="$(xcrun simctl create Budgetify-Test com.apple.CoreSimulator.SimDeviceType.iPhone-13 "$runtime" || xcrun simctl create Budgetify-Test com.apple.CoreSimulator.SimDeviceType.iPhone-17 "$runtime")"
trap 'xcrun simctl shutdown "$udid" || true; xcrun simctl delete "$udid" || true' EXIT
xcrun simctl boot "$udid"
xcodebuild -quiet -project Wallet.xcodeproj -scheme Wallet -configuration Debug -sdk iphonesimulator \
  -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$PWD/output/sim" CODE_SIGNING_ALLOWED=NO build
xcrun simctl bootstatus "$udid" -b
app=output/sim/Build/Products/Debug-iphonesimulator/Wallet.app
xcrun simctl install "$udid" "$app"
bundle=com.42not31.budgetify.ios27
shot() {
  name=$1; shift
  launched=$(xcrun simctl launch --terminate-running-process "$udid" "$bundle" "$@")
  echo "$launched"
  sleep 4
  kill -0 "${launched##* }"
  xcrun simctl io "$udid" screenshot "output/preview/$name.png"
}
shot Fresh
shot Wallet -previewData
shot Activity -previewData -activity
shot Expense -previewData -expense
xcrun simctl ui "$udid" appearance dark
shot Plans -previewData -plans
shot Dark -previewData
xcrun simctl ui "$udid" content_size accessibility-extra-large
shot Large -previewData
