#!/bin/sh
set -eu

mkdir -p "$HOME/Library/org.swift.swiftpm/security"
repository_path="${CI_PRIMARY_REPOSITORY_PATH:?CI_PRIMARY_REPOSITORY_PATH is required by Xcode Cloud}"
cp "$repository_path/ci_scripts/macros.json" "$HOME/Library/org.swift.swiftpm/security/macros.json"
