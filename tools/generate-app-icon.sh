#!/bin/sh
# Rebuilds AppIcon.appiconset from LocalMLXShared/LocalMLXAvatar.swift.
set -eu
cd "$(dirname "$0")/.."
build="$(mktemp -d)"
trap 'rm -rf "$build"' EXIT
swiftc -parse-as-library -o "$build/icon" "LocalMLXShared/LocalMLXAvatar.swift" tools/generate-app-icon.swift
"$build/icon" "Local MLX/Assets.xcassets/AppIcon.appiconset"
