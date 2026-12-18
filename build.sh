#!/bin/zsh
# build/iphonemic.app と配布用の build/iphonemic.zip を作る(Xcode 本体は不要。Command Line Tools だけで動く)
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR=/Library/Developer/CommandLineTools

app=build/iphonemic.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 main.swift -o "$app/Contents/MacOS/iphonemic"
codesign --force --options runtime --sign - "$app"
echo "$PWD/$app"
ditto -c -k --keepParent "$app" build/iphonemic.zip
