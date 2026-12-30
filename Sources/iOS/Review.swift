import SwiftUI

struct Review: View {
    let input: ReviewInput
    let saved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pages: [Page]
    @State private var title: String
    @State private var saving = false
    @State private var issue: String?
    @State private var discard = false

    init(input: ReviewInput, saved: @escaping () -> Void) {
        self.input = input
        self.saved = saved
        _pages = State(initialValue: input.pages)
        _title = State(initialValue: input.title)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("File name") {
                    TextField("Title", text: $title).submitLabel(.done)
                    Label(input.folder ?? "Scans", systemImage: "folder")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Section {
                    ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                        HStack(spacing: 16) {
                            PageThumbnail(page: page, width: 64)
                            Text("Page \(index + 1)")
                            Spacer()
                            Button {
                                if let position = pages.firstIndex(where: { $0.id == page.id }) {
                                    pages[position].rotate()
                                }
                            } label: {
                                Image(systemName: "rotate.right").frame(width: 44, height: 44)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Rotate page \(index + 1) clockwise")
                            .accessibilityValue("\(page.rotation) degrees")
                        }
                    }
                    .onMove { pages.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { pages.remove(atOffsets: $0) }
                } header: {
                    Text("Pages · \(pages.count)")
                } footer: {
                    Text("Use Edit to reorder or remove pages. The original PDFs stay unchanged.")
                }
            }
            .navigationTitle(input.draft == nil ? "Edit pages" : "Review scan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard") { discard = true }
                        .confirmationDialog("Discard these changes?", isPresented: $discard, titleVisibility: .visible) {
                            Button("Discard", role: .destructive) { dismiss() }
                        }
                }
                ToolbarItem(placement: .primaryAction) { EditButton() }
                ToolbarItem(placement: .bottomBar) {
                    Button(action: save) {
                        if saving { ProgressView() } else { Text(input.draft == nil ? "Save a copy" : "Save PDF") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(pages.isEmpty || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .disabled(saving)
            .scanError($issue)
        }
        .interactiveDismissDisabled()
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                try await ScanStore.shared.create(pages, title: title, folder: input.folder)
                saved()
                dismiss()
            } catch { issue = error.localizedDescription }
        }
    }
}

struct PageThumbnail: View {
    let page: Page
    let width: CGFloat
    @State private var image: UIImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .rotationEffect(.degrees(Double(page.rotation)))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: page.rotation)
            } else {
                Image(systemName: "doc.richtext.fill").foregroundStyle(Color.accentColor)
            }
        }
        .frame(width: width, height: width)
        .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
        .accessibilityHidden(true)
        .task(id: page.source) {
            let source = page
            let result = await Task.detached(priority: .utility) {
                try? PageImages.thumbnail(source, limit: 200)
            }.value
            if !Task.isCancelled { image = result }
        }
        .onDisappear { image = nil }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            image = nil
        }
    }
}

extension View {
    func scanError(_ error: Binding<String?>) -> some View {
        alert("FolioScan", isPresented: Binding(
            get: { error.wrappedValue != nil },
            set: { if !$0 { error.wrappedValue = nil } }
        )) {
            Button("OK", role: .cancel) { error.wrappedValue = nil }
        } message: { Text(error.wrappedValue ?? "") }
    }
}
