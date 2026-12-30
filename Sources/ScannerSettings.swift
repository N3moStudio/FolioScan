import SwiftUI
import LocalAuthentication

struct ScannerSettings: View {
    let destination: (() -> AnyView)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var access = AccessState()
    @State private var context: LAContext?
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Group {
                if access.isOpen, let destination {
                    if phase == .active {
                        destination()
                    } else {
                        Image(systemName: "lock.fill").accessibilityLabel("Locked")
                    }
                } else {
                    settings
                }
            }
            .navigationTitle(access.isOpen && destination != nil ? "Instagram" : "Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { lock(); dismiss() }
                }
            }
        }
        .onChange(of: phase) { _, newPhase in
            switch newPhase {
            case .background:
                lock()
                dismiss()
            case .active:
                access.didBecomeActive()
            default:
                // Face ID can temporarily make the scene inactive during a challenge.
                if access.isOpen { lock() }
            }
        }
        .onDisappear { lock() }
    }

    private var settings: some View {
        Form {
            Section {
                LabeledContent("Native view", value: destination == nil ? "Unavailable" : "Included")
                if access.isOpen && destination == nil {
                    Label("Device authentication passed", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.teal)
                    Button("Lock again") { lock() }
                } else {
                    Button(action: authenticate) {
                        HStack {
                            Label(destination == nil ? "Test device authentication" : "Open Instagram",
                                  systemImage: "faceid")
                            if access.isChecking { Spacer(); ProgressView() }
                        }
                    }.disabled(access.isChecking || phase != .active)
                }
                if let message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("Instagram")
            } footer: {
                Text(destination == nil
                     ? "Instagram is not included in this build. You can check Face ID or your iPhone passcode here."
                     : "Verify your identity to open Instagram. Leaving FolioScan locks it again.")
            }
            Section("Documents") {
                Label("Saved on this iPhone", systemImage: "internaldrive")
                Text("Share a PDF to Files to keep a copy before removing FolioScan.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("FolioScan") {
                LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
            }
        }
    }

    private func authenticate() {
        guard phase == .active, let token = access.begin() else { return }
        message = nil
        let challenge = LAContext()
        var error: NSError?
        guard challenge.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            access.lock()
            message = error?.localizedDescription ?? "Set up a device passcode in Settings first."
            return
        }
        context = challenge
        let reason = destination == nil ? "Test device authentication in FolioScan." : "Open Instagram in FolioScan."
        challenge.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { allowed, error in
            let errorText = error?.localizedDescription
            DispatchQueue.main.async {
                guard access.finish(token, allowed: allowed, active: phase == .active) else { return }
                context = nil
                if !allowed { message = errorText ?? "Authentication failed. Try again." }
            }
        }
    }

    private func lock() {
        access.lock()
        context?.invalidate()
        context = nil
        message = nil
    }
}
