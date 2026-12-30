import SwiftUI
import LocalAuthentication

@MainActor
private final class LocalChallenge: DeviceChallenge {
    private let context = LAContext()

    func evaluate(reason: String) async throws -> Bool {
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            if let error { throw error }
            throw ChallengeUnavailable()
        }
        return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
    }

    func invalidate() { context.invalidate() }

    private struct ChallengeUnavailable: LocalizedError {
        var errorDescription: String? { "Set up a device passcode in Settings first." }
    }
}

struct ScannerSettings: View {
    let destination: HostDestination?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var gate = AccessGate()
    @State private var path: [String] = []

    var body: some View {
        let presenting = gate.isOpen && destination != nil
        NavigationStack(path: $path) {
            Form {
                Section {
                    Label("Saved on this iPhone", systemImage: "internaldrive")
                } header: {
                    Text("Documents")
                } footer: {
                    Text("Export important PDFs to Files before removing FolioScan.")
                }
                Section {
                    NavigationLink(value: "about") {
                        Label("About", systemImage: "info.circle")
                    }
                    .accessibilityIdentifier("settings.about")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { _ in
                about
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { gate.lock(); dismiss() }
                }
            }
        }
        .onChange(of: path) { _, path in
            if path.isEmpty { gate.lock() }
        }
        .onChange(of: phase, initial: true) { _, newPhase in
            switch newPhase {
            case .active: gate.becameActive()
            case .inactive: gate.resignedActive()
            default: gate.backgrounded()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            gate.backgrounded()
        }
        .fullScreenCover(isPresented: Binding(
            get: { presenting },
            set: { if !$0 { gate.lock() } }
        ), onDismiss: { gate.lock() }) {
            if let destination {
                ProtectedView(gate: gate, destination: destination)
            }
        }
    }

    private var about: some View {
        Form {
            Section("FolioScan") {
                LabeledContent("Version", value: appInfo("CFBundleShortVersionString"))
                LabeledContent("Build", value: appInfo("CFBundleVersion"))
            }
            Section {
                Button(action: authenticate) {
                    HStack {
                        Label("II", systemImage: "faceid")
                        Spacer()
                        if gate.checking {
                            ProgressView()
                        } else {
                            Text(status).foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityLabel("II, Instagram")
                .accessibilityIdentifier("about.ii")
                .accessibilityHint(description)
                .disabled(gate.checking || gate.isOpen || phase != .active)
                if gate.isOpen && destination == nil {
                    Label("Device authentication passed", systemImage: "checkmark.circle.fill")
                    Button("Lock again") { gate.lock() }
                }
                if let message = gate.message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            } footer: {
                Text(description)
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var status: String {
        switch destination?.kind {
        case .instagram: return "Instagram"
        case .demonstration: return "Host demo"
        case nil: return "Unavailable"
        }
    }

    private var description: String {
        switch destination?.kind {
        case .instagram: return "Authenticate to open Instagram. Leaving FolioScan locks it again."
        case .demonstration:
            return "Instagram integration is unavailable. Try the native host demo with Face ID or your device passcode."
        case nil: return "Instagram is unavailable. Tap II to test device authentication."
        }
    }

    private func appInfo(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "—"
    }

    private func authenticate() {
        let reason = destination?.kind == .instagram ? "Open Instagram in FolioScan." : "Verify your identity in FolioScan."
        Task { @MainActor in
            guard path.last == "about", phase == .active else { return }
            await gate.unlock(using: LocalChallenge(), reason: reason)
        }
    }
}

struct ProtectedView: View {
    let gate: AccessGate
    let destination: HostDestination
    @Environment(\.scenePhase) private var phase
    @State private var content: AnyView?

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()
            if phase == .active && gate.isOpen {
                content
                    .safeAreaInset(edge: .top) {
                        HStack {
                            Spacer()
                            Button { gate.lock() } label: {
                                Label("Lock and close", systemImage: "lock.fill")
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("host.lock")
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 4)
                        .background(.regularMaterial)
                    }
            } else {
                Image(systemName: "lock.fill").accessibilityLabel("Locked")
            }
        }
        .interactiveDismissDisabled()
        .onChange(of: phase, initial: true) { _, newPhase in
            switch newPhase {
            case .active:
                if gate.isOpen && content == nil { content = destination.makeView() }
            case .inactive:
                gate.resignedActive()
                content = nil
            default:
                gate.backgrounded()
                content = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            gate.backgrounded()
            content = nil
        }
    }
}
