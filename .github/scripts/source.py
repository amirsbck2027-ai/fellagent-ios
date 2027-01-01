"""Writes apps.json, the source SideStore and AltStore read to offer updates."""
import json
import os
import plistlib
import sys
from datetime import datetime, timezone

ipa, out = sys.argv[1:3]
repo = os.environ["GITHUB_REPOSITORY"]
owner = os.environ["GITHUB_REPOSITORY_OWNER"]
with open("Info.plist", "rb") as f:
    info = plistlib.load(f)

icon = f"https://raw.githubusercontent.com/{repo}/main/Resources/AppIcon.png"
json.dump(
    {
        "name": "Fella",
        "identifier": "ai.amirsbck.fella.source",
        "iconURL": icon,
        "apps": [
            {
                "name": "Fella",
                "bundleIdentifier": "ai.amirsbck.fella",
                "developerName": owner,
                "subtitle": "Looks after your websites.",
                "localizedDescription": "Looks after your websites.",
                "iconURL": icon,
                "versions": [
                    {
                        "version": info["CFBundleShortVersionString"],
                        "buildVersion": info["CFBundleVersion"],
                        "date": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                        "size": os.path.getsize(ipa),
                        "minOSVersion": "17.0",
                        "downloadURL": f"https://github.com/{repo}/releases/download/latest/Fella.ipa",
                    }
                ],
                "appPermissions": {
                    "entitlements": [],
                    "privacy": {k: v for k, v in info.items() if k.endswith("UsageDescription")},
                },
            }
        ],
        "news": [],
    },
    open(out, "w"),
    indent=2,
)
