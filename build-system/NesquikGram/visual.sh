#!/bin/bash
set -euo pipefail
module=submodules/NesquikGramMod
out="$RUNNER_TEMP/NG-visual"
app="$RUNNER_TEMP/NGVisual.app"
bundle=org.nesquik.gram.visual
mkdir -p "$app" "$out"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun swiftc -parse-as-library -swift-version 5 -target "$(uname -m)-apple-ios15.0-simulator" -sdk "$sdk" \
    "$module"/Sources/*.swift build-system/NesquikGram/VisualMain.swift -o "$app/NGVisual"
python3 - "$app" "$bundle" <<'PY'
import plistlib,sys,pathlib
data = dict(CFBundleExecutable="NGVisual", CFBundleIdentifier=sys.argv[2], CFBundleDisplayName="Nesquik Gram",
    CFBundleName="NGVisual", CFBundleDevelopmentRegion="ru", CFBundlePackageType="APPL",
    CFBundleVersion="1", CFBundleShortVersionString="1.0", MinimumOSVersion="15.0",
    CFBundleSupportedPlatforms=["iPhoneSimulator"], UIDeviceFamily=[1],
    LSRequiresIPhoneOS=True, UILaunchScreen={}, UIUserInterfaceStyle="Dark",
    UIApplicationSceneManifest={"UIApplicationSupportsMultipleScenes":False,"UISceneConfigurations":{}})
(pathlib.Path(sys.argv[1]) / 'Info.plist').write_bytes(plistlib.dumps(data))
PY
codesign --force -s - "$app"
xcrun simctl list -j devices available > "$RUNNER_TEMP/ng-devices.json"
id=$(python3 - "$RUNNER_TEMP/ng-devices.json" <<'PY'
import json,sys
all=json.load(open(sys.argv[1]))['devices']
devices=[(rt,d) for rt in sorted(all, reverse=True) if '.iOS-' in rt for d in all[rt] if d['name'].startswith('iPhone')]
if not devices: sys.exit("No iOS simulator runtime")
wanted=["iPhone 16","iPhone 17","iPhone 15","iPhone 16 Pro","iPhone 17 Pro","iPhone 16e"]
rt,d=min(devices,key=lambda x:wanted.index(x[1]["name"]) if x[1]["name"] in wanted else 50)
print(d["name"],rt,file=sys.stderr)
print(d["udid"])
PY
)
xcrun simctl bootstatus "$id" -b
xcrun simctl install "$id" "$app"
home=$(xcrun simctl get_app_container "$id" "$bundle" data)
xcrun simctl io "$id" recordVideo --codec=h264 "$out/Settings.mov" &
rec=$!
finish() {
    kill -INT "$rec" 2>/dev/null || true
    wait "$rec" || true
}
trap finish EXIT
xcrun simctl launch "$id" "$bundle" -AppleLanguages '(ru)' -AppleLocale ru_RU
for i in {1..50}; do
    if [[ -f "$home/Documents/ready" ]]; then break; fi
    sleep 1
done
if [[ ! -f "$home/Documents/ready" ]]; then
    xcrun simctl io "$id" screenshot "$out/Startup.png"
    xcrun simctl spawn "$id" log show --last 1m --predicate 'process == "NGVisual"' | tail -60
    exit 1
fi
wait_for_scene() {
    for i in {1..50}; do
        if [[ -f "$home/Documents/$1" ]]; then return 0; fi
        sleep 1
    done
    echo "Missing signal $1"
    exit 1
}
sleep 3
xcrun simctl io "$id" screenshot "$out/Menu.png"
touch "$home/Documents/scroll"
wait_for_scene scrolled
sleep 1
xcrun simctl io "$id" screenshot "$out/Weather.png"
for mode in 0 1 2 3; do
    touch "$home/Documents/show-$mode"
    wait_for_scene "preview-$mode"
    sleep 3
    xcrun simctl io "$id" screenshot "$out/Mode-$mode.png"
done
touch "$home/Documents/show-4"
for i in {1..25}; do
    if [[ -f "$home/Documents/complete" ]]; then break; fi
    sleep 1
done
test -f "$home/Documents/complete"
sleep 1
xcrun simctl io "$id" screenshot "$out/Off.png"
finish
trap - EXIT
test -s "$out/Settings.mov"
echo "Verified the actual settings table and five live changes of the weather mode."
