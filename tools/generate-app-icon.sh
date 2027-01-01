#!/bin/sh
# Rebuilds AppIcon.appiconset from the avatar in LocalMLXShared.
set -eu
cd "$(dirname "$0")/.."
build="$(mktemp -d)"
trap 'rm -rf "$build"' EXIT
swiftc -parse-as-library -o "$build/icon" "LocalMLXShared/AvatarStyle.swift" "LocalMLXShared/AvatarShapes.swift" LocalMLXShared/LocalMLXAvatar*.swift tools/generate-app-icon.swift
"$build/icon" "Local MLX/Assets.xcassets/AppIcon.appiconset"
