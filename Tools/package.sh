#!/bin/bash
set -euo pipefail
app=build/DerivedData/Build/Products/Release-iphoneos/FolioScan.app
kit="$app/Frameworks/FolioScanKit.framework"
for binary in "$app/FolioScan" "$kit/FolioScanKit"; do
    test -x "$binary"
    xcrun lipo -verify_arch arm64 "$binary"
    xcrun vtool -show-build "$binary" | grep -E 'platform IOS[[:space:]]*$'
done
mkdir -p build/Payload
ditto "$app" build/Payload/FolioScan.app
cd build
/usr/bin/zip -qry FolioScan-unsigned.ipa Payload
unzip -tq FolioScan-unsigned.ipa
python3 ../Tools/verify_ipa.py FolioScan-unsigned.ipa "$GITHUB_RUN_NUMBER"
shasum -a 256 FolioScan-unsigned.ipa > SHA256SUMS
shasum -a 256 -c SHA256SUMS
cat SHA256SUMS >> "$GITHUB_STEP_SUMMARY"
