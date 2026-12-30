import plistlib
import tempfile
import unittest
import zipfile
from pathlib import Path
from metadata import metadata, LIMIT


class MetadataTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name) / "example.ipa"
        self.data = {"CFBundleIdentifier": "example.test", "CFBundleShortVersionString": "460.0.0",
                     "CFBundleVersion": "120", "MinimumOSVersion": "17.0"}

    def test_main_app_only(self):
        with zipfile.ZipFile(self.path, "w") as z:
            z.writestr("Payload/A.app/PlugIns/Share.appex/Info.plist", b"wrong")
            z.writestr("Payload/A.app/Info.plist", plistlib.dumps(self.data, fmt=plistlib.FMT_BINARY))
        self.assertEqual(metadata(self.path), self.data)

    def test_plist(self):
        path = self.path.with_suffix(".plist")
        path.write_bytes(plistlib.dumps(self.data))
        self.assertEqual(metadata(path), self.data)

    def test_ambiguous(self):
        with zipfile.ZipFile(self.path, "w") as z:
            for name in ("A", "B"):
                z.writestr("Payload/" + name + ".app/Info.plist", plistlib.dumps(self.data))
        with self.assertRaises(ValueError):
            metadata(self.path)

    def test_oversize(self):
        with zipfile.ZipFile(self.path, "w", compression=zipfile.ZIP_DEFLATED) as z:
            z.writestr("Payload/A.app/Info.plist", b" " * (LIMIT + 1))
        with self.assertRaises(ValueError):
            metadata(self.path)
