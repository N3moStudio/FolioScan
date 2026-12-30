# Verification checklist

Check the Actions result for the exact commit. A passing parse checks Swift syntax only. A simulator run must include the test step before it counts as executed. A download proves neither signing nor physical-device behavior.

## Automated coverage

| Suite | Scope |
| --- | --- |
| Tests/AccessChecks.swift and Tests/Core/AccessTests.swift | Single challenge, stale completion, success, failure, cancellation, interrupted challenge, dismissal, cold and warm state, permission decisions |
| Tests/Core/StoreTests.swift | Existing library discovery, protected writes, duplicate prevention, invalid names, text search, movement, renaming, deletion and reopening the store |
| Tools/test_*.py | Synthetic plist and IPA fixtures, permissions, version, unexpected payloads, simulator selection |
| Tests/Native/DocumentTests.swift | UIKit image fixtures, memory warning during review, multipage PDF save and reopen, rotation, merge, page removal, split rollback, compression, Vision recognition of an image-only PDF and text indexing |
| Tests/Native/HostTests.swift | UIKit presentation style, lazy provider, showing and removing an injected native destination with a test challenge |
| Tests/UI/LaunchTests.swift | Cold launch, settings path, background and foreground, exit and relaunch on a simulator |

Test challenges are compiled only into test targets. The app uses LocalAuthentication. Camera permission decisions are tested separately from the device prompt. A posted memory warning does not reproduce a system termination.

## Signed iPhone session

Use a non-sensitive paper sample. Record the phone model, OS, build, test outcome and any unexpected behavior. Do not include private scans, account state or credentials in public issue reports.

1. Launch into Scans. In both appearances, review the empty state, folder actions, search, VoiceOver labels, enlarged text and Reduce Motion.
2. Deny camera access. Verify useful guidance and that photo import still works. Allow access in device Settings and retry. Capture two pages, adjust corners, cancel once, repeat and save. Check orientation, cropping, zoom and the saved order.
3. Import two images, rotate one, reorder, delete a page and save. Try an existing name and cancel a deletion. Relaunch and verify both originals. Rename and move one into a folder.
4. Recognize a distinctive printed phrase. Search from Scans and from its folder. Move the indexed file and verify its text is still searchable. Delete the file and verify search no longer finds it.
5. Merge documents, inspect the order, split the result and reopen both parts. Compress a large scan and compare legibility and size. Export to Files, then open the exported copy outside the scanner. Verify the originals were preserved.
6. Navigate to Settings → About → II. Cancel the prompt, fail a biometric attempt, then use a successful Face ID or passcode attempt. Check that only success opens the labeled scratchpad. Type a test note and select Lock and close. Require a new prompt and verify the note is gone.
7. Repeat while backgrounding during the prompt and after success. Check the app switcher for protected content, resume and require fresh authentication. Force quit, relaunch and verify Scans opens without revealing the scratchpad.
8. Review a large batch while observing memory in Instruments. Confirm no lost pages after a warning. Measure peak memory during saving and recognition. Discard a draft and verify cleanup.

Instagram verification belongs to a separately authorized private host build and requires the prerequisites in [Integration](Integration.md).
