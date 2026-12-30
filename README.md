# FolioScan

An iPhone scanner and a native screen transition test for iOS 17 and later. This repository contains original scanner code only. It does not contain Instagram, a web client, a login form or a third-party app loader. Passing this test says nothing about Instagram 460.0.0 compatibility.

## Try the scanner

Push these sources to the main branch or run **Actions → Build scanner test IPA**. The macOS job uses XcodeGen to create the project and builds an unsigned iPhone package. The artifact contains the scanner IPA and its SHA-256 checksum. It is public for three days in a public repository. Sign the scanner using your normal iOS development setup before installing. No signing credentials are needed by CI.

1. Tap **Scan document** and photograph two test pages. Review the corners and accept the scans.
2. Use **Edit** to reorder pages, name the PDF and save. Open it, zoom and share a copy to Files.
3. Relaunch and search for the title. Saving another file with that name should leave the first PDF intact.
4. Tap the lock icon, try a wrong value and then enter the public test code **4600**. The confirmation is a native screen in this app. Leaving the app resets the demo.
5. Swipe on a document to test deletion and cancellation.

The code screen is a demonstration, not access control. Never enter a real PIN. Scans live in the app's local Documents folder. Export important scans before uninstalling. Large batches are held in memory during review, so start with a few pages.

## Local build on macOS

Install Xcode and XcodeGen. Run the following from the project root.

```sh
xcrun swift Tools/Icon.swift
xcodegen generate
open FolioScan.xcodeproj
```

Choose a development team in Signing & Capabilities and run on an iPhone. Camera capture needs a supported physical device.

## Check a version privately

Run `python3 Tools/metadata.py /path/to/file.ipa` or supply the main Info.plist. Only the bundle identifier, release, build and minimum OS are printed. This cannot verify authenticity or runtime compatibility. Run `python3 -m unittest discover -s Tools` to check the reader with synthetic files.

Keep private files, signing material, other apps and downloads outside this public repository. The workflow checks for accidental inclusions after a push, by which point committed files are already public.
