import SwiftUI
import XCTest
@testable import FolioScanKit

@MainActor
private final class Approved: DeviceChallenge {
    func evaluate(reason: String) async throws -> Bool { true }
    func invalidate() {}
}

final class HostTests: XCTestCase {
    @MainActor func testControllerIsFullScreenAndProviderLazy() async {
        var built = false
        let controller = FolioScanController.scanner {
            built = true
            return UIViewController()
        }
        controller.loadViewIfNeeded()
        XCTAssertEqual(controller.modalPresentationStyle, .fullScreen)
        XCTAssertFalse(built)
    }

    @MainActor func testProtectedViewRemovedWhenLocked() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let gate = AccessGate()
        let shown = expectation(description: "Native destination appeared")
        let closed = expectation(description: "Native destination disappeared")
        let destination = HostDestination(kind: .demonstration) {
            AnyView(Text("Protected").onAppear { shown.fulfill() }.onDisappear { closed.fulfill() })
        }
        gate.becameActive()
        await gate.unlock(using: Approved(), reason: "Test")
        let window = UIWindow(windowScene: scene)
        let previous = scene.windows.first(where: { $0.isKeyWindow })
        defer {
            window.isHidden = true
            previous?.makeKeyAndVisible()
        }
        window.rootViewController = UIHostingController(rootView: ProtectedView(gate: gate, destination: destination))
        window.makeKeyAndVisible()
        await fulfillment(of: [shown], timeout: 5)
        gate.backgrounded()
        await fulfillment(of: [closed], timeout: 5)
        gate.becameActive()
        XCTAssertFalse(gate.isOpen)
    }
}
