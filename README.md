# FolioScan

FolioScan is an iPhone document scanner and a reusable iOS 17+ Swift framework. The app opens directly in **Scans**. No account, subscription, analytics service or server is required.

**Instagram is unavailable in this build.** The native demonstration host at **Settings → About → II** uses Face ID or the device passcode to open temporary session notes. Locking closes the notes and discards their contents. This exercises the host contract without accessing Instagram. See the [integration assessment and host API](docs/Integration.md) for the 460.0.0 findings, source references and remaining requirements.

## Work with documents

1. Tap **Scan document** on a supported iPhone. VisionKit handles page detection, corner adjustment and perspective correction. Use the photo button to import images in selection order.
2. Set a name, rotate pages and use **Edit** to reorder or delete them. Save the PDF. An existing file with that name stays intact.
3. Open a document to zoom, share, edit pages or recognize text. Recognition runs on demand. Select or share the result, or search by recognized text later. Searching from Scans includes folders.
4. Use **More actions** in the preview to append PDFs in selection order, split after a page, compress a copy or save to Files. Editing and merging create new PDFs. Compression rasterizes pages and may lose detail. It saves only when the copy is smaller.
5. Use the folder button to create a folder. The menu beside a document supports moving, renaming, sharing and deletion. Empty folders can be deleted with a swipe.

Existing PDFs in Documents/Scans are discovered directly. New PDFs, temporary images and recognized text are written with complete file protection. Text lives in a hidden sidecar that moves and deletes with the document. Sharing the PDF does not share this index. The device authentication gate applies only to the host destination. Export important PDFs before uninstalling.

## Build and test

On macOS, install Xcode with an iOS SDK and XcodeGen. Generate the app icon and project from the repository root.

```sh
xcrun swift Tools/Icon.swift
xcodegen generate
open FolioScan.xcodeproj
```

Select the FolioScan scheme. Use **Product → Test** with an iPhone simulator. For a physical phone, use an authorized development team and provisioning profile. The app and framework must be signed together. See the [verification checklist](docs/Verification.md).

On Linux, run the portable checks with a Swift toolchain and Python 3.

```sh
swift test -Xswiftc -use-ld=lld
swiftc -frontend -parse Sources/*.swift Sources/iOS/*.swift App/*.swift
python3 -m unittest discover -s Tools -v
```

[Check scanner and authentication](https://github.com/N3moStudio/FolioScan/actions/workflows/verify.yml) runs portable tests on Linux. [Build FolioScan for iPhone](https://github.com/N3moStudio/FolioScan/actions/workflows/build.yml) uses a standard macOS runner, compiles the native framework and app, checks both ARM64 binaries, validates metadata and packages an **unsigned scanner demo**. Both workflows support **Run workflow**. The native job prefers an iPhone 17 Pro Max simulator and records a skip if no compatible iPhone is available.

The native workflow uploads only the scanner demo IPA and SHA256SUMS for three days. Check the simulator step separately because packaging precedes those tests. Download the artifact from the run, extract it and run `shasum -a 256 -c SHA256SUMS` in its directory. An unsigned IPA cannot be installed directly. No private signing credentials are requested in Actions.

## Keep private inputs private

Keep third-party binaries, provisioning profiles, certificates and credentials outside this checkout and every public artifact. A workflow check after a push cannot prevent publication of committed files. For an optional local metadata check use `python3 Tools/metadata.py /private/path/to/app.ipa` or supply the main Info.plist. The reader prints only the bundle ID, version, build and minimum OS. These values do not establish authenticity or compatibility.
