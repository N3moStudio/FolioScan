import FolioScanKit
import SwiftUI

@main
struct FolioScanApp: App {
    var body: some Scene {
        WindowGroup {
            FolioScanHome.demonstration { SessionNotes() }
        }
    }
}

/// The demo owns this ephemeral UI. Nothing here is persisted or passed to the scanner.
private struct SessionNotes: View {
    @State private var text = ""
    @FocusState private var editing: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Label("Native host demo", systemImage: "lock.open.fill")
                    .font(.headline).foregroundStyle(.secondary)
                Text("This scratchpad clears when you lock or leave FolioScan. Instagram isn’t connected.")
                    .font(.subheadline)
                TextEditor(text: $text)
                    .focused($editing)
                    .padding(8)
                    .scrollContentBackground(.hidden)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityLabel("Temporary note")
                HStack {
                    Text("\(text.count) characters").foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear", role: .destructive) { text = "" }.disabled(text.isEmpty)
                }
            }
            .padding()
            .navigationTitle("Session notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if editing {
                    ToolbarItem(placement: .keyboard) {
                        Button("Done") { editing = false }
                    }
                }
            }
        }
    }
}
