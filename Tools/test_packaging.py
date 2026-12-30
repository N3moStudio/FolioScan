import io
import plistlib
import unittest
import zipfile
from simulator import select
from verify_ipa import APP, KIT, IDENTIFIER, verify


def fixture(extra=None, camera=True):
    data = io.BytesIO()
    with zipfile.ZipFile(data, "w") as archive:
        for path, executable, identifier in [(APP, "FolioScan", IDENTIFIER), (KIT, "FolioScanKit", IDENTIFIER + ".kit")]:
            info = dict(CFBundleExecutable=executable, CFBundleIdentifier=identifier,
                        CFBundleVersion="45", CFBundleShortVersionString="0.3.0", MinimumOSVersion="17.0",
                        CFBundleSupportedPlatforms=["iPhoneOS"], UIDeviceFamily=[1], NSFaceIDUsageDescription="Access")
            if camera:
                info["NSCameraUsageDescription"] = "Scan"
            archive.writestr(path + "Info.plist", plistlib.dumps(info))
            archive.writestr(path + executable, b"fixture")
        if extra:
            archive.writestr(extra, b"unexpected")
    return data


class PackagingTests(unittest.TestCase):
    def test_scanner_only(self):
        verify(fixture(), "45")
        for extra in ("Payload/B.app/Info.plist", APP + "foreign.ipa", APP + "Frameworks/Other.framework/Other",
                      APP + "embedded.mobileprovision", APP + "PlugIns/Test.appex/Test"):
            with self.subTest(extra=extra), self.assertRaises(ValueError):
                verify(fixture(extra=extra), "45")

    def test_version_and_permission(self):
        with self.assertRaises(ValueError):
            verify(fixture(), "46")
        with self.assertRaises(ValueError):
            verify(fixture(camera=False), "45")

    def test_simulator_preference(self):
        devices = {"apple.iOS-26-0": [dict(name="iPhone 17 Pro Max", udid="one", isAvailable=True)],
                   "apple.iOS-26-1": [dict(name="iPhone 17", udid="two", isAvailable=True)]}
        self.assertEqual(select(devices), "one")
        devices["apple.iOS-26-0"][0]["isAvailable"] = False
        self.assertEqual(select(devices), "two")
        self.assertEqual(select({}), "")
