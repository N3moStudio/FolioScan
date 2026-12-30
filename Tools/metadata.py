"""Read main app metadata locally. Never extract or execute an IPA."""
import argparse
import json
import plistlib
import re
import zipfile
from pathlib import Path

FIELDS = ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion", "MinimumOSVersion")
LIMIT = 4 * 1024 * 1024


def metadata(path):
    path = Path(path)
    if path.suffix.lower() == ".plist":
        with path.open("rb") as stream:
            raw = stream.read(LIMIT + 1)
    else:
        with zipfile.ZipFile(path) as ipa:
            items = [entry for entry in ipa.infolist() if
                     re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", entry.filename)]
            if len(items) != 1:
                raise ValueError("Expected exactly one main app Info.plist")
            with ipa.open(items[0]) as stream:
                raw = stream.read(LIMIT + 1)
    if len(raw) > LIMIT:
        raise ValueError("Oversize property list")
    info = plistlib.loads(raw)
    if not isinstance(info, dict):
        raise ValueError("Invalid app metadata")
    return {key: info.get(key) for key in FIELDS}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file")
    parser.add_argument("--expect-id")
    args = parser.parse_args()
    result = metadata(args.file)
    print(json.dumps(result, indent=2))
    if args.expect_id and result["CFBundleIdentifier"] != args.expect_id:
        raise SystemExit("Unexpected bundle identifier")
