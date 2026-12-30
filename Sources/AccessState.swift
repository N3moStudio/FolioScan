import Foundation

/// One challenge per presentation. A delayed callback cannot reopen a closed screen.
struct AccessState {
    private enum Phase {
        case locked, checking(UUID), approved(UUID), open
    }
    private var phase: Phase = .locked
    var isOpen: Bool {
        if case .open = phase { return true }
        return false
    }
    var isChecking: Bool {
        switch phase {
        case .checking, .approved: return true
        default: return false
        }
    }

    mutating func begin() -> UUID? {
        guard case .locked = phase else { return nil }
        let id = UUID()
        phase = .checking(id)
        return id
    }

    @discardableResult
    mutating func finish(_ id: UUID, allowed: Bool, active: Bool) -> Bool {
        guard case .checking(let expected) = phase, expected == id else { return false }
        if !allowed { phase = .locked }
        else { phase = active ? .open : .approved(id) }
        return true
    }

    mutating func didBecomeActive() {
        if case .approved = phase { phase = .open }
    }

    mutating func lock() { phase = .locked }
}

enum CameraPermission {
    case authorized, undetermined, denied, restricted

    enum Action: Equatable {
        case capture, request, explainDenial, unavailable
    }

    func action(supported: Bool) -> Action {
        guard supported else { return .unavailable }
        switch self {
        case .authorized: return .capture
        case .undetermined: return .request
        case .denied, .restricted: return .explainDenial
        }
    }
}
