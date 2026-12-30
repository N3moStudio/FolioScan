"""Check only the scanner demo built from this checkout."""
import plistlib
import sys
import zipfile
from pathlib import PurePosixPath

APP = "Payload/FolioScan.app/"
KIT = APP + "Frameworks/FolioScanKit.framework/"
IDENTIFIER = "com.n3mostudio.folioscan"


def verify(path, build):
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        if len(set(names)) != len(names) or z.testzip() is not None:
            raise ValueError("Duplicate or damaged payload")
        for name in names:
            if name == "Payload/":
                continue
            if not name.startswith(APP) or ".." in PurePosixPath(name).parts:
                raise ValueError("Unexpected payload path")
            if name.lower().endswith((".ipa", ".mobileprovision", ".p12", ".pem", ".key", ".cer", ".zip", ".p8", ".pfx", ".provisionprofile")):
                raise ValueError("Unexpected embedded material")
            inner = name[len(APP):]
            if any(part.lower().endswith((".app", ".appex", ".xctest")) for part in inner.split("/")):
                raise ValueError("Unexpected application or test target")
            if ".framework/" in inner and not name.startswith(KIT):
                raise ValueError("Unexpected framework")
        for folder, identifier, executable in [(APP, IDENTIFIER, "FolioScan"),
                                                (KIT, IDENTIFIER + ".kit", "FolioScanKit")]:
            info = plistlib.loads(z.read(folder + "Info.plist"))
            expected = {"CFBundleIdentifier": identifier, "CFBundleVersion": str(build),
                        "CFBundleShortVersionString": "0.3.0", "CFBundleExecutable": executable,
                        "MinimumOSVersion": "17.0", "CFBundleSupportedPlatforms": ["iPhoneOS"]}
            for key, value in expected.items():
                if info.get(key) != value:
                    raise ValueError(f"Unexpected {identifier} {key}: {info.get(key)}")
            if z.getinfo(folder + executable).file_size == 0:
                raise ValueError("Empty executable")
            if folder == APP:
                for key in ("NSCameraUsageDescription", "NSFaceIDUsageDescription"):
                    if not info.get(key, "").strip():
                        raise ValueError(f"Missing {key}")
                if info.get("UIDeviceFamily") != [1]:
                    raise ValueError("Expected iPhone app")
            print(identifier, info["CFBundleShortVersionString"], info["CFBundleVersion"])


if __name__ == "__main__":
    verify(sys.argv[1], sys.argv[2])
