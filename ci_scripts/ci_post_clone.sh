#!/bin/sh
set -eu

mkdir -p "$HOME/Library/org.swift.swiftpm/security"
cp "$CI_WORKSPACE/ci_scripts/macros.json" "$HOME/Library/org.swift.swiftpm/security/macros.json"
