#!/bin/bash
set -euo pipefail
mkdir -p output
# Asset compilation can succeed on damaged PNGs. Validate every chunk first.
python3 - <<'PY'
from pathlib import Path
import struct, zlib
data = Path('Budgetify/Assets.xcassets/AppIcon.appiconset/Icon.png').read_bytes()
assert data[:8] == b'\x89PNG\r\n\x1a\n'
pos = 8
while pos < len(data):
    length, kind = struct.unpack_from('>I4s', data, pos)
    end = pos + 8 + length
    assert zlib.crc32(data[pos+4:end]) == struct.unpack_from('>I', data, end)[0], kind
    if kind == b'IHDR':
        assert struct.unpack_from('>II', data, pos+8) == (1024, 1024)
    pos = end + 4
assert pos == len(data) and kind == b'IEND'
print("App icon verified")
PY
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
xcrun swiftc -parse-as-library -swift-version 5 -target "$(uname -m)-apple-macosx15.0" Budgetify/Models.swift Budgetify/BudgetifyStore.swift Checks/LedgerTests.swift -o output/ledger-tests
output/ledger-tests
xcodebuild -quiet -project Wallet.xcodeproj -scheme Wallet -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' -derivedDataPath "$PWD/output/derived" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= build
cd output
mkdir -p Payload
ditto derived/Build/Products/Release-iphoneos/Wallet.app Payload/Wallet.app
binary=Payload/Wallet.app/Wallet
test -x "$binary"
xcrun lipo -verify_arch arm64 "$binary"
xcrun vtool -show-build "$binary"
python3 - <<'PY'
import plistlib
p=plistlib.load(open('Payload/Wallet.app/Info.plist','rb'))
for k in ['CFBundleDisplayName','CFBundleIdentifier','CFBundleVersion','MinimumOSVersion','DTSDKName','UIDeviceFamily']:
    print(k,p[k])
assert p['CFBundleIdentifier']=='com.42not31.budgetify.ios27'
assert p['MinimumOSVersion']=='27.0' and p['UIDeviceFamily']==[1]
assert p['DTSDKName'].startswith('iphoneos27')
PY
zip -qry Budgetify.ipa Payload
unzip -tq Budgetify.ipa
shasum -a 256 Budgetify.ipa | tee SHA256SUMS.txt
