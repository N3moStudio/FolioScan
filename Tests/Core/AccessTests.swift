import XCTest
@testable import FolioScanKit

@MainActor
private final class Challenge: DeviceChallenge {
    var invalidated = false
    let result: () async throws -> Bool
    init(_ result: @escaping () async throws -> Bool) { self.result = result }
    func evaluate(reason: String) async throws -> Bool { try await result() }
    func invalidate() { invalidated = true }
}

final class AccessTests: XCTestCase {
    @MainActor func testColdWarmAndDismissal() async {
        let gate = AccessGate()
        let success = Challenge { true }
        XCTAssertFalse(gate.isOpen)
        gate.becameActive()
        await gate.unlock(using: success, reason: "test")
        XCTAssertTrue(gate.isOpen)
        gate.lock()
        XCTAssertFalse(gate.isOpen)
        await gate.unlock(using: success, reason: "test")
        gate.resignedActive()
        gate.backgrounded()
        gate.becameActive()
        XCTAssertFalse(gate.isOpen)
        XCTAssertFalse(AccessGate().isOpen)
    }

    @MainActor func testFailedAndCancelled() async {
        let gate = AccessGate()
        gate.becameActive()
        for challenge in [Challenge { false }, Challenge { throw CancellationError() }] {
            await gate.unlock(using: challenge, reason: "test")
            XCTAssertFalse(gate.isOpen)
            XCTAssertFalse(gate.checking)
            XCTAssertNotNil(gate.message)
        }
    }

    @MainActor func testLateSuccessAfterBackgroundIsRejected() async {
        let gate = AccessGate()
        gate.becameActive()
        let delayed = Challenge {
            gate.backgrounded()
            gate.becameActive()
            return true
        }
        await gate.unlock(using: delayed, reason: "test")
        XCTAssertTrue(delayed.invalidated)
        XCTAssertFalse(gate.isOpen)
        XCTAssertFalse(gate.checking)
    }

    @MainActor func testSystemSheetMayDeactivateDuringChallenge() async {
        let gate = AccessGate()
        gate.becameActive()
        await gate.unlock(using: Challenge {
            gate.resignedActive()
            return true
        }, reason: "test")
        XCTAssertFalse(gate.isOpen)
        gate.becameActive()
        XCTAssertTrue(gate.isOpen)
        gate.resignedActive()
        gate.becameActive()
        XCTAssertFalse(gate.isOpen)
    }

    func testCameraPolicy() {
        XCTAssertEqual(CameraPermission.authorized.action(supported: true), .capture)
        XCTAssertEqual(CameraPermission.authorized.action(supported: false), .unavailable)
        XCTAssertEqual(CameraPermission.undetermined.action(supported: true), .request)
        XCTAssertEqual(CameraPermission.denied.action(supported: true), .explainDenial)
        XCTAssertEqual(CameraPermission.restricted.action(supported: true), .explainDenial)
    }
}

extension AccessTests {
    @MainActor func testDismissDuringChallengeAndRetry() async {
        let gate = AccessGate()
        gate.becameActive()
        let old = Challenge {
            gate.lock()
            await gate.unlock(using: Challenge { false }, reason: "Retry")
            return true
        }
        await gate.unlock(using: old, reason: "First")
        XCTAssertTrue(old.invalidated)
        XCTAssertFalse(gate.isOpen)
        XCTAssertNotNil(gate.message)
        await gate.unlock(using: Challenge { true }, reason: "New")
        XCTAssertNil(gate.message)
        XCTAssertTrue(gate.isOpen)
    }
}
