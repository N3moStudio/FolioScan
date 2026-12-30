import Foundation
import Observation

@MainActor
protocol DeviceChallenge: AnyObject {
    func evaluate(reason: String) async throws -> Bool
    func invalidate()
}

/// Each scene owns its gate. No authentication state survives a new instance.
@MainActor @Observable
final class AccessGate {
    private var access = AccessState()
    private var challenge: DeviceChallenge?
    private var active = false
    private(set) var message: String?

    var isOpen: Bool { active && access.isOpen }
    var checking: Bool { access.isChecking }

    func becameActive() {
        active = true
        access.didBecomeActive()
    }

    func resignedActive() {
        active = false
        // The system authentication sheet may temporarily deactivate the scene.
        if access.isOpen { lock() }
    }

    func backgrounded() {
        active = false
        lock()
    }

    func unlock(using challenge: DeviceChallenge, reason: String) async {
        guard active, let id = access.begin() else { return }
        message = nil
        self.challenge = challenge
        let allowed: Bool
        var failure: String?
        do {
            allowed = try await challenge.evaluate(reason: reason)
        } catch {
            allowed = false
            failure = error.localizedDescription
        }
        guard access.finish(id, allowed: allowed, active: active) else { return }
        self.challenge = nil
        if !allowed { message = failure ?? "Couldn’t verify your identity. Try again." }
    }

    func lock() {
        access.lock()
        challenge?.invalidate()
        challenge = nil
        message = nil
    }
}
