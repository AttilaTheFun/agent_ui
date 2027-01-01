#!/bin/bash
# Whether AgentUI's thread stays where it is being read: Examples/ThreadCheck,
# built and run on an iPhone simulator of its own ("AgentUI thread check").
# The release job runs it in juicebox; run it here before pushing a change
# to what moves the thread.
#
#   Tools/thread_check.sh
#
# Its lines say what moved, by how many points and in how many frames. Fails
# when one does, or the app never ends. Needs Xcode.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode_27.2.app ]; then
    export DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer
fi
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/ThreadCheck.app"
id=dev.agent-ui.ThreadCheck
mkdir "$app"
cat > "$app/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleExecutable</key><string>ThreadCheck</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>18.0</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
</dict></plist>
PLIST

# Built as an app's release is: how long a pass takes is part of it.
compile() {
    xcrun -sdk iphonesimulator swiftc -O -wmo -swift-version 6 -target "$(uname -m)-apple-ios18.0-simulator" -I "$work" -L "$work" "$@"
}
for module in MarkdownViews AgentUI; do
    compile -parse-as-library -emit-module -emit-library -static -module-name "$module" \
        -emit-module-path "$work/$module.swiftmodule" -o "$work/lib$module.a" Sources/"$module"/*.swift
done
compile -parse-as-library -module-name ThreadCheck -lAgentUI -lMarkdownViews -o "$app/ThreadCheck" Examples/ThreadCheck/*.swift
codesign --force --sign - "$app" 2> /dev/null

name="AgentUI thread check"
sim="$(xcrun simctl list devices | grep -F "$name (" | grep -o '[0-9A-F-]\{36\}' | sed -n 1p || true)"
[ -n "$sim" ] || sim="$(xcrun simctl create "$name" "iPhone 17")"
xcrun simctl boot "$sim" 2> /dev/null || true
xcrun simctl bootstatus "$sim" > /dev/null
xcrun simctl install "$sim" "$app"
# A simulator just booted may not bring up the first app it is given, and
# draws slowly for minutes the first time.
for try in 1 2 3; do
    perl -e 'alarm 500; exec @ARGV' xcrun simctl launch --console --terminate-running-process "$sim" "$id" 2>&1 | tee "$work/log" | grep --line-buffered '^ThreadCheck' || true
    ! grep -q '^ThreadCheck' "$work/log" || break
    echo "The app said nothing (try $try of 3)"
    tail -5 "$work/log"
done
xcrun simctl shutdown "$sim" 2> /dev/null || true
grep -q '^ThreadCheck: passed' "$work/log"
