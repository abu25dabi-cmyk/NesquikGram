#!/bin/bash
set -euo pipefail
module=submodules/NesquikGramMod
out="$(mktemp -d)"
xcrun swiftc -swift-version 5 "$module/Sources/LocalData.swift" "$module/Tests/main.swift" -o "$out/check"
"$out/check"
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun swiftc -typecheck -swift-version 5 -parse-as-library -module-name NesquikGramMod -target arm64-apple-ios15.0 -sdk "$sdk" "$module"/Sources/*.swift
for group in Gifts Contacts Money; do
    if [[ -d "$module/$group" ]]; then
        xcrun swiftc -frontend -parse -target arm64-apple-ios15.0 "$module/$group"/*.swift
    fi
done
python3 -I build-system/NesquikGram/verify_ipa.py --self-test
