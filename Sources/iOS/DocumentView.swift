import PDFKit
import SwiftUI

private enum DocumentAction: String, Identifiable {
    case edit = "Edit pages"
    case merge = "Merge PDFs"
    case split = "Split PDF"
    case compress = "Compress PDF"
    case text = "Recognize text"
    case export = "Save to Files"
    var id: String { rawValue }
}

struct DocumentView: View {
    let file: ScanFile
    @State private var action: DocumentAction?
    @State private var pageCount: Int?
    @State private var notice: String?

    var body: some View {
        Group {
            if pageCount == 0 {
                ContentUnavailableView("Unable to open PDF", systemImage: "doc.badge.ellipsis",
                                       description: Text("The document may be locked or damaged."))
            } else {
                PDFPreview(file: file.url) { pageCount = $0 }
            }
        }
        .navigationTitle(file.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: file.url)
            }
            ToolbarItem(placement: .bottomBar) {
                Button("Edit pages", systemImage: "rectangle.stack") { action = .edit }
                    .disabled((pageCount ?? 0) == 0)
            }
            ToolbarItem(placement: .bottomBar) {
                Button("Recognize text", systemImage: "text.viewfinder") { action = .text }
                    .disabled((pageCount ?? 0) == 0)
            }
            ToolbarItem(placement: .bottomBar) {
                Menu {
                    Button("Merge PDFs", systemImage: "doc.on.doc") { action = .merge }
                        .disabled((pageCount ?? 0) == 0)
                    Button("Split PDF", systemImage: "scissors") { action = .split }
                        .disabled((pageCount ?? 0) < 2)
                    Button("Compress PDF", systemImage: "arrow.down.right.and.arrow.up.left") { action = .compress }
                        .disabled((pageCount ?? 0) == 0)
                    Button("Save to Files", systemImage: "folder") { action = .export }
                } label: {
                    Label("More actions", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $action) { choice in
            if choice == .export {
                ExportPicker(url: file.url)
            } else {
                DocumentTool(file: file, action: choice, count: pageCount ?? 0) { message in
                    notice = message
                }
            }
        }
        .alert("Saved to \(file.folder ?? "Scans")", isPresented: Binding(
            get: { notice != nil && action == nil }, set: { if !$0 { notice = nil } }
        )) {
            Button("OK", role: .cancel) { notice = nil }
        } message: { Text(notice ?? "") }
    }
}

private struct DocumentTool: View {
    let file: ScanFile
    let action: DocumentAction
    let count: Int
    let completed: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var candidates: [ScanFile] = []
    @State private var selected: [ScanFile] = []
    @State private var title = ""
    @State private var splitAfter = 1
    @State private var review: ReviewInput?
    @State private var text = ""
    @State private var pending = true
    @State private var writing = false
    @State private var issue: String?

    var body: some View {
        Group {
            if let review {
                Review(input: review) { completed("A new PDF was saved. The original is unchanged.") }
            } else {
                NavigationStack {
                    Group {
                        if pending || writing {
                            ProgressView(action.rawValue)
                        } else if let issue {
                            ContentUnavailableView("Couldn’t finish", systemImage: "exclamationmark.triangle",
                                                   description: Text(issue))
                        } else {
                            editor
                        }
                    }
                    .navigationTitle(action.rawValue)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { dismiss() }.disabled(writing)
                        }
                        if !pending && !writing && issue == nil {
                            ToolbarItem(placement: .confirmationAction) {
                                if action == .text {
                                    ShareLink(item: text)
                                } else if action == .merge {
                                    Button("Next") { save() }.disabled(selected.isEmpty)
                                } else if action == .split || action == .compress {
                                    Button("Save") { save() }.disabled(title.isEmpty)
                                }
                            }
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled(writing || review != nil)
        .task { await prepare() }
    }

    @ViewBuilder private var editor: some View {
        switch action {
        case .text:
            ScrollView {
                Text(text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding()
            }
        case .merge:
            if candidates.isEmpty {
                ContentUnavailableView("Add another PDF", systemImage: "doc.on.doc",
                                       description: Text("Scan or import another document to merge it with this one."))
            } else {
                List {
                    Section {
                        ForEach(candidates) { other in
                            Button {
                                if let index = selected.firstIndex(of: other) {
                                    selected.remove(at: index)
                                } else {
                                    selected.append(other)
                                }
                            } label: {
                                HStack {
                                    DocumentLabel(file: other, showFolder: true).foregroundStyle(.primary)
                                    Spacer()
                                    if let index = selected.firstIndex(of: other) {
                                        Text("\(index + 1)").font(.headline.monospacedDigit())
                                    } else {
                                        Image(systemName: "circle").foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .accessibilityValue(selected.contains(other) ? "Selected" : "Not selected")
                        }
                    } header: {
                        Text("Append to \(file.title) in selection order")
                    }
                }
            }
        case .split, .compress:
            Form {
                Section("File name") { TextField("Name", text: $title) }
                if action == .split {
                    Section {
                        Stepper("Split after page \(splitAfter)", value: $splitAfter, in: 1...max(1, count - 1))
                        Text("\(title) 1.pdf · pages 1–\(splitAfter)")
                        Text("\(title) 2.pdf · pages \(splitAfter + 1)–\(count)")
                    } footer: {
                        Text("Both parts are saved alongside the original.")
                    }
                } else {
                    Text("Create a smaller image-based copy. Fine detail and selectable text may be lost. The original stays intact.")
                }
            }
        case .edit, .export: EmptyView()
        }
    }

    private func prepare() async {
        defer { pending = false }
        do {
            switch action {
            case .edit: try await loadReview()
            case .merge:
                candidates = try await ScanStore.shared.list(recursive: true).files.filter { $0.url != file.url }
            case .text: text = try await ScanStore.shared.recognize(file)
            case .split: title = file.title + " Part"
            case .compress: title = file.title + " Small"
            case .export: break
            }
        } catch { issue = error.localizedDescription }
    }

    private func loadReview() async throws {
        let pages = try await ScanStore.shared.pages(of: [file] + selected)
        review = ReviewInput(pages: pages, title: file.title + (selected.isEmpty ? " Copy" : " Merged"),
                             folder: file.folder, draft: nil)
    }

    private func save() {
        writing = true
        Task {
            defer { writing = false }
            do {
                switch action {
                case .merge:
                    try await loadReview()
                    return
                case .split:
                    try await ScanStore.shared.split(file, after: splitAfter, title: title)
                    completed("Both parts were saved. The original is unchanged.")
                case .compress:
                    let small = try await ScanStore.shared.compress(file, title: title)
                    let savings = ByteCountFormatter.string(fromByteCount: file.bytes - small.bytes, countStyle: .file)
                    completed("\(small.title).pdf is \(savings) smaller.")
                default: return
                }
                dismiss()
            } catch { issue = error.localizedDescription }
        }
    }
}

private struct PDFPreview: UIViewRepresentable {
    let file: URL
    let loaded: (Int) -> Void
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        let document = PDFDocument(url: file)
        view.document = document
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        let count = document?.isLocked == false ? (document?.pageCount ?? 0) : 0
        DispatchQueue.main.async { loaded(count) }
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}

private struct ExportPicker: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: [url], asCopy: true)
    }
    func updateUIViewController(_ picker: UIDocumentPickerViewController, context: Context) {}
}
