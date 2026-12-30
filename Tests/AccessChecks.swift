import Foundation

@main
enum AccessChecks {
    static func main() {
        var state = AccessState()
        precondition(!state.isOpen && !state.isChecking)
        let first = state.begin()!
        precondition(state.begin() == nil)
        precondition(!state.finish(UUID(), allowed: true, active: true))
        precondition(state.isChecking && !state.isOpen)
        state.finish(first, allowed: false, active: true)
        precondition(!state.isOpen && !state.isChecking)
        let cancelled = state.begin()!
        state.lock()
        let retry = state.begin()!
        precondition(!state.finish(cancelled, allowed: true, active: true))
        precondition(state.isChecking)
        state.finish(retry, allowed: true, active: false)
        precondition(!state.isOpen)
        state.didBecomeActive()
        precondition(state.isOpen && state.begin() == nil)
        state.lock()
        precondition(!state.isOpen)
        let interrupted = state.begin()!
        state.finish(interrupted, allowed: true, active: false)
        state.lock()
        state.didBecomeActive()
        precondition(!state.isOpen)
        let good = state.begin()!
        state.finish(good, allowed: true, active: true)
        precondition(state.isOpen)
        state.lock()
        precondition(!state.finish(good, allowed: true, active: true))
        precondition(!state.isOpen)
        print("Access checks passed")
    }
}
