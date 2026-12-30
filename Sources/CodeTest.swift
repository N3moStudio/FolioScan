import SwiftUI

/// UI-only test. No stored password, account, or private content.
struct CodeTest: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var input = ""
    @State private var unlocked = false
    @State private var incorrect = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                if unlocked {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 60)).foregroundStyle(.teal)
                    Text("Native view test passed").font(.title2.bold())
                    Text("This screen is inside FolioScan. Instagram is not included in this test.")
                        .foregroundStyle(.secondary)
                    Button("Return to scans") { dismiss() }.buttonStyle(.borderedProminent)
                } else {
                    Image(systemName: "lock").font(.largeTitle)
                    Text("Test the code screen").font(.title2.bold())
                    Text("Use the public demo code 4600. Do not enter your own PIN.")
                        .foregroundStyle(.secondary)
                    SecureField("Demo code", text: $input)
                        .textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                        .frame(width: 150)
                    if incorrect { Text("Incorrect demo code.").foregroundStyle(.red) }
                    Button("Continue") {
                        unlocked = input == "4600"
                        incorrect = !unlocked
                        input = ""
                    }.buttonStyle(.borderedProminent).disabled(input.isEmpty)
                }
            }
            .multilineTextAlignment(.center).padding(28)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .onChange(of: phase) { _, state in
            if state != .active {
                unlocked = false
                input = ""
                incorrect = false
            }
        }
    }
}
