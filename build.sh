#!/bin/sh
# Builds Agent Mode.app, installs it in /Applications and opens it.
set -eu
cd "$(dirname "$0")"

build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
new="$build/Agent Mode.app"
mkdir -p "$new/Contents/MacOS" "$new/Contents/Resources"
cp Info.plist "$new/Contents/"
cp setup.sh AppIcon.icns "$new/Contents/Resources/"
xcrun swiftc -O -o "$new/Contents/MacOS/AgentMode" main.swift
codesign --force --sign - "$new"

pkill -x AgentMode || true
while pgrep -x AgentMode > /dev/null; do sleep 0.1; done
rm -rf "/Applications/Agent Mode.app"
mv "$new" /Applications/
open "/Applications/Agent Mode.app"
