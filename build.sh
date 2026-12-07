#!/bin/bash
# Builds Endoscope.app next to this script. Requires: xcode-select --install
set -e
cd "$(dirname "$0")"
APP=Endoscope.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
swiftc -O main.swift -o "$APP/Contents/MacOS/Endoscope" -framework AppKit
cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Endoscope</string>
<key>CFBundleIdentifier</key><string>local.endoscope.viewer</string>
<key>CFBundleExecutable</key><string>Endoscope</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>12.0</string>
<key>NSLocalNetworkUsageDescription</key><string>Connects to your WiFi endoscope to show live video.</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppTransportSecurity</key><dict><key>NSAllowsArbitraryLoads</key><true/><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PL
codesign --force -s - "$APP"
echo "Built $(pwd)/$APP"
