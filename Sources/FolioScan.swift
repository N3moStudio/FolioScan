import SwiftUI
import VisionKit
import PDFKit

#if !SWIFT_PACKAGE
@main
struct FolioScanApp: App {
    var body: some Scene {
        WindowGroup { FolioScanHome() }
    }
}

#endif

/// The optional destination is constructed only after successful device authentication.
public struct FolioScanHome: View {
    private let destination: (() -> AnyView)?

    public init() { destination = nil }

    public init<Content: View>(@ViewBuilder instagram: @escaping () -> Content) {
        destination = { AnyView(instagram()) }
    }

    public var body: some View {
        LibraryView(destination: destination).tint(.teal)
    }
}

private enum Panel: Identifiable {
    case camera, review, settings
    var id: String { String(describing: self) }
}

private struct LibraryView: View {
    let destination: (() -> AnyView)?
    @State private var files: [URL] = []
    @State private var pages: [UIImage] = []
    @State private var panel: Panel?
    @State private var nextReview = false
    @State private var error: String?
    @State private var query = ""
    @State private var pendingDeletion: URL?
    @State private var title = ""
    private let folder = URL.documentsDirectory.appending(path: "Scans", directoryHint: .isDirectory)
    private var matches: [URL] {
        files.filter { query.isEmpty || $0.lastPathComponent.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if files.isEmpty {
                    ContentUnavailableView("Your first scan", systemImage: "doc.viewfinder",
                        description: Text("Capture several pages at once. Your PDFs stay on this iPhone."))
                } else if matches.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    List(matches, id: \.self) { file in
                        NavigationLink {
                            DocumentView(file: file)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(file.deletingPathExtension().lastPathComponent)
                                        .font(.headline).lineLimit(2)
                                    if let date = try? file.resourceValues(forKeys: [.creationDateKey]).creationDate {
                                        Text(date.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }.padding(.vertical, 5)
                            } icon: {
                                Image(systemName: "doc.richtext.fill").foregroundStyle(.teal)
                            }
                        }
                        .swipeActions {
                            Button("Delete", role: .destructive) { pendingDeletion = file }
                        }
                    }
                }
            }
            .navigationTitle("Scans")
            .searchable(text: $query, prompt: "Find a PDF")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { panel = .settings } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    if VNDocumentCameraViewController.isSupported {
                        panel = .camera
                    } else {
                        error = "Document scanning requires a supported iPhone with camera access."
                    }
                } label: {
                    Label("Scan document", systemImage: "doc.viewfinder")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent).tint(.teal).padding()
            }
        }
        .task { reload() }
        .fullScreenCover(item: $panel, onDismiss: {
            if nextReview {
                nextReview = false
                panel = .review
            } else {
                pages = []
            }
        }) { item in
            switch item {
            case .camera:
                Scanner { result in
                    switch result {
                    case .success(let captured):
                        pages = captured
                        title = "Scan " + Date.now.formatted(.iso8601).replacingOccurrences(of: ":", with: "-")
                        nextReview = !captured.isEmpty
                    case .failure(let issue):
                        error = issue.localizedDescription
                    }
                    panel = nil
                }.ignoresSafeArea()
            case .review:
                Review(pages: $pages, title: $title, save: save)
            case .settings:
                ScannerSettings(destination: destination)
            }
        }
        .alert("Scanner", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
        .confirmationDialog("Delete this PDF permanently?", isPresented: Binding(
            get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }
        ), titleVisibility: .visible, presenting: pendingDeletion) { file in
            Button("Delete PDF", role: .destructive) {
                do { try FileManager.default.removeItem(at: file); reload() }
                catch { self.error = error.localizedDescription }
            }
        }
    }

    private func reload() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])
                .filter { $0.pathExtension.lowercased() == "pdf" }
                .sorted { lhs, rhs in
                    let a = try? lhs.resourceValues(forKeys: [.creationDateKey]).creationDate
                    let b = try? rhs.resourceValues(forKeys: [.creationDateKey]).creationDate
                    return (a ?? .distantPast) > (b ?? .distantPast)
                }
        } catch { self.error = error.localizedDescription }
    }

    private func save() throws {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !clean.hasPrefix("."), !clean.contains("/"), !clean.contains(":"),
              clean.utf8.count <= 200 else { throw ScanIssue.name }
        let file = folder.appendingPathComponent(clean + ".pdf")
        guard !FileManager.default.fileExists(atPath: file.path) else { throw ScanIssue.duplicate }
        let document = PDFDocument()
        for image in pages {
            guard let page = PDFPage(image: image) else { throw ScanIssue.page }
            document.insert(page, at: document.pageCount)
        }
        guard document.pageCount > 0, let data = document.dataRepresentation() else { throw ScanIssue.page }
        try data.write(to: file, options: [.withoutOverwriting, .completeFileProtection])
        query = ""
        reload()
        panel = nil
    }
}

private enum ScanIssue: LocalizedError {
    case name, duplicate, page
    var errorDescription: String? {
        switch self {
        case .name: return "Choose a short document name without slashes, colons or a leading dot."
        case .duplicate: return "A PDF already has this name. Choose a different one."
        case .page: return "A page could not be saved. Try scanning it again."
        }
    }
}

private struct Scanner: UIViewControllerRepresentable {
    let finish: (Result<[UIImage], Error>) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ camera: VNDocumentCameraViewController, context: Context) {}
    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let finish: (Result<[UIImage], Error>) -> Void
        init(_ finish: @escaping (Result<[UIImage], Error>) -> Void) { self.finish = finish }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            finish(.success([]))
        }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            finish(.failure(error))
        }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            finish(.success((0..<scan.pageCount).map { scan.imageOfPage(at: $0) }))
        }
    }
}

private struct Review: View {
    @Binding var pages: [UIImage]
    @Binding var title: String
    let save: () throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var issue: String?
    var body: some View {
        NavigationStack {
            List {
                Section("File name") { TextField("Title", text: $title) }
                Section("Pages") {
                    ForEach(pages.indices, id: \.self) { index in
                        HStack {
                            Image(uiImage: pages[index]).resizable().scaledToFit().frame(width: 72, height: 90)
                            Text("Page \(index + 1)")
                        }
                    }
                    .onMove { pages.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { pages.remove(atOffsets: $0) }
                }
                if let issue { Text(issue).foregroundStyle(.red) }
            }
            .navigationTitle("Review scan")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Discard") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
                ToolbarItem(placement: .bottomBar) {
                    Button("Save PDF") {
                        do { try save() } catch { issue = error.localizedDescription }
                    }.buttonStyle(.borderedProminent).disabled(pages.isEmpty)
                }
            }
        }
    }
}

private struct DocumentView: View {
    let file: URL
    var body: some View {
        PDFPreview(file: file)
            .navigationTitle(file.deletingPathExtension().lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ShareLink(item: file) }
    }
}

private struct PDFPreview: UIViewRepresentable {
    let file: URL
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.document = PDFDocument(url: file)
        view.autoScales = true
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}
