#!/bin/sh
# Rebuilds AppIcon.appiconset from Local MLX/Views/Shared/LocalMLXAvatar.swift.
set -eu
cd "$(dirname "$0")/.."
build="$(mktemp -d)"
trap 'rm -rf "$build"' EXIT
swiftc -parse-as-library -o "$build/icon" "Local MLX/Views/Shared/LocalMLXAvatar.swift" tools/generate-app-icon.swift
"$build/icon" "Local MLX/Assets.xcassets/AppIcon.appiconset"
