# Native integration assessment

## Plan A · Instagram owns the app

An authorized Instagram team could link FolioScanKit into a host build and install its scanner as the initial full-screen interface. The host would keep responsibility for the feed, Reels, Stories, messages, account management, navigation, playback, animations and login persistence. FolioScan needs only a factory for a host-owned native view or controller.

**Blocked for the supplied target.** No supported extension point for installing the scanner into the shipping Instagram app or embedding the complete consumer app UI was identified in the available materials. [Meta’s Instagram API](https://www.postman.com/meta/instagram/documentation/6yqw8pt/instagram-api) describes operations for professional accounts. The [platform changelog](https://developers.facebook.com/docs/instagram/platform/instagram-api/changelog/) describes API permissions. Neither provides the native app or its navigation stack. [Apple’s signing model](https://support.apple.com/guide/security/app-code-signing-process-sec7c917bf14/web) requires embedded app code to be authorized and signed with the host. An IPA is a packaged app. It supplies neither an integration contract nor an entitlement to integrate.

The reported target is Instagram 460.0.0, build 1144609474, com.burbn.instagram, ARM64, minimum iOS 16.3, iPhoneOS 27.1 SDK, on iPhone 17 Pro Max. These values came from the project brief. No private package was opened, uploaded or tested. Architecture and SDK labels cannot establish UI, signing, entitlement, or session compatibility. FolioScanKit retains the existing iOS 17 minimum. A host supporting iOS 16.3 would also need an authorized deployment strategy or a separate backport.

### Evidence from the reference projects

* [SCInsta at 7bb7180](https://github.com/SoCuul/SCInsta/tree/7bb71807190518ed45d21c716704c38e45a19253) separates features, settings and download logic, splits build jobs by deliverable and records a tested version in its release checklist. Its README reports **418.2.0**. Its packaging approach depends on modifying another app and does not establish a supported host API. No implementation, binaries or packaging steps from it are used here.
* [Elsepin at c4247ca](https://github.com/N3moStudio/Elsepin/tree/c4247caf96f50304c1d54fc99a8e74b18d9b4976) informed the compact native settings flow, separation of portable checks from device validation, XcodeGen configuration and versioned artifact checks. FolioScan has its own artwork, storage and product identity.

### Required handoff

1. Obtain authorization from the owner of the host app, and either an editable host target or a vendor-supported native interface for this version. The provider must supply a fresh, presentable root with no existing parent and must keep private account state inside the host.
2. Agree on deployment targets, scene creation and teardown, host routing, app identity, entitlements, signing, and private distribution. A host with its own windows, deep links or background restoration must route every protected presentation through its authorization policy. This framework controls only the views it presents.
3. Build within that authorized private environment and validate 460.0.0 on the target phone. Test each native surface, return navigation, lock, session continuity, media suspension and account switching. Keep the host and its credentials out of this repository and public Actions artifacts.

## Plan B · FolioScanKit and the demonstration app

The XcodeGen app links a separate framework. Swift Package Manager also exposes the library. The public demonstration uses an ephemeral scratchpad with a character count and Clear action. It is explicitly labeled in About and after authentication. It does not provide Instagram or sign anyone into an account.

A SwiftUI host can use the scanner alone or supply an authorized factory.

```swift
import FolioScanKit
import SwiftUI

struct HostRoot<Destination: View>: View {
    let makeDestination: @MainActor () -> Destination

    var body: some View {
        FolioScanHome(instagram: makeDestination)
    }
}
```

For a scanner without a destination, use `FolioScanHome()`. In UIKit use `FolioScanController.scanner()` or `FolioScanController.scanner(instagramProvider:)`. The framework exposes the controller factory to Objective-C.

```objc
#import <FolioScanKit/FolioScanKit-Swift.h>

UIViewController *MakeScanner(UIViewController *(^provider)(void)) {
    return [FSFolioScan scannerWithInstagramProvider:provider];
}
```

Install the returned controller as the root or present it full screen on the main thread. The presenting host owns dismissal of the scanner. Supply NSCameraUsageDescription and NSFaceIDUsageDescription in the host Info.plist. Documents are scoped to its sandbox. Moving to another bundle does not migrate library files automatically.

The gate uses [device owner authentication](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication) and a new LAContext for each attempt. A result received while inactive waits for activation. Backgrounding cancels an unfinished prompt and revokes any approval. Closing or leaving the protected surface resets the gate. No credential, token, cookie, or persistent unlock flag is part of this interface. No browser or launcher fallback exists.
