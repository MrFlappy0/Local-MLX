#!/bin/sh
set -eu

home_dir="${HOME:?HOME is required to configure SwiftPM macro trust}"
repository_path="${CI_PRIMARY_REPOSITORY_PATH:-}"

if [ -z "$repository_path" ]; then
    echo "error: CI_PRIMARY_REPOSITORY_PATH is required by Xcode Cloud (or CI runner workspace)." >&2
    exit 1
fi

if [ ! -d "$repository_path" ]; then
    echo "error: Repository directory does not exist: $repository_path" >&2
    exit 1
fi

macros_source="$repository_path/ci_scripts/macros.json"
if [ ! -f "$macros_source" ] || [ ! -s "$macros_source" ]; then
    echo "error: Missing or empty SwiftPM macro trust file: $macros_source" >&2
    exit 1
fi

if command -v python3 >/dev/null 2>&1; then
    python3 - "$macros_source" <<'PY'
import json, sys

path = sys.argv[1]
try:
    data = json.loads(open(path, "r", encoding="utf-8").read())
except Exception as exc:
    print(f"error: Invalid JSON in {path}: {exc}", file=sys.stderr)
    sys.exit(1)

if not isinstance(data, list) or not data:
    print(f"error: {path} must be a non-empty JSON array.", file=sys.stderr)
    sys.exit(1)

required = ("fingerprint", "packageIdentity", "targetName")
for index, entry in enumerate(data):
    if not isinstance(entry, dict) or any(not isinstance(entry.get(k), str) or not entry.get(k) for k in required):
        print(f"error: {path}[{index}] must define non-empty strings for {required}.", file=sys.stderr)
        sys.exit(1)
PY
fi

security_dir="$home_dir/Library/org.swift.swiftpm/security"
mkdir -p "$security_dir"

tmp_target="$security_dir/macros.json.tmp.$$"
trap 'rm -f "$tmp_target"' EXIT
cp "$macros_source" "$tmp_target"
mv "$tmp_target" "$security_dir/macros.json"
trap - EXIT

echo "Configured SwiftPM macro trust at $security_dir/macros.json"
