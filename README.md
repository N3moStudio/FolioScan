# FolioScan

An iPhone document scanner for iOS 17 and later. The app opens on Scans. The Settings gear contains a clearly labeled Instagram section with an availability indicator and an iOS device authentication check.

**The standalone build does not include Instagram.** It does not open another app, use a web view, handle account credentials or incorporate any third-party IPA. Device authentication uses Face ID or the system passcode. No test PIN is stored.

## Try the scanner

Push these sources to the main branch or run **Actions → Build FolioScan for iPhone**. The macOS job uses XcodeGen to create the project and builds an unsigned iPhone package. The artifact contains the scanner IPA and its SHA-256 checksum. It is public for three days in a public repository. Sign the scanner using your normal iOS development setup before installing. No signing credentials are needed by CI.

1. Tap **Scan document** and photograph two test pages. Review the corners and accept the scans.
2. Use **Edit** to reorder pages, name the PDF and save. Open it, zoom and share a copy to Files.
3. Relaunch and search for the title. Saving another file with that name should leave the first PDF intact.
4. Open **Settings → Instagram → Test device authentication**. Cancel the prompt and confirm no success state is shown. Try again using Face ID or your device passcode.
5. Send the app to the background. Return to the scanner and verify that Settings requires authentication again.
6. Swipe on a document to test deletion and cancellation.

Scans live in the app’s local Documents folder. Export important scans before uninstalling. Large batches are held in memory during review, so start with a few pages.

## Native integration

The Swift package exposes `FolioScanKit` for an iOS project that has its own authorized native destination. Use `FolioScanHome()` for standalone mode. The `FolioScanHome(instagram:)` initializer accepts a SwiftUI view builder, which runs after authentication. The host supplies that view and must include camera and Face ID usage descriptions. A compiled IPA cannot be passed as a SwiftUI view.

The access check protects the destination inside this view. It does not control another installed app, encrypt documents, or authorize Instagram accounts. Linux runs state-transition tests, syntax checks and metadata tests. The macOS workflow compiles the iPhone app and checks the arm64 binary and permission strings.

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
