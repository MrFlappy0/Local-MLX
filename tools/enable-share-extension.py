#!/usr/bin/env python3
"""Adds the share extension to the app. Run once, after signing in to Xcode > Settings > Accounts."""
from pathlib import Path

project = Path(__file__).resolve().parent.parent / "Local MLX.xcodeproj" / "project.xcproj"
text = project.read_text()
if '"LocalMLXShare",\n      ],' in text:
    raise SystemExit("The share extension is already enabled.")

embed = ('"target-membership": [ { "build-phase": "Local MLX/copy/Embed Foundation Extensions", '
         '"header-preservation": "remove-on-copy" } ]')
product = '"id": "000000000000000000000320", "type": "wrapper.app-extension", "index": false'
dependencies = '"dependencies": [\n        "LocalMLXWidgets",\n'
for anchor in (product, dependencies):
    if text.count(anchor) != 1:
        raise SystemExit("The project file changed; add LocalMLXShare to the app in Xcode instead.")

text = text.replace(product, f"{product}, {embed}")
text = text.replace(dependencies, dependencies + '        "LocalMLXShare",\n')
project.write_text(text)
print("Share extension enabled. Build the app in Xcode.")
