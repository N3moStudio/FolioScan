import SwiftUI
import PhotosUI
import VisionKit

struct LibraryView: View {
    let destination: HostDestination?
    var body: some View {
        NavigationStack {
            FolderView(folder: nil, destination: destination)
                .navigationDestination(for: String.self) { name in
                    FolderView(folder: name, destination: destination)
                }
                .navigationDestination(for: ScanFile.self) { file in
                    DocumentView(file: file)
                }
        }
    }
}

private enum Panel: Identifiable {
    case camera, review(ReviewInput), settings
    var id: Int {
        switch self {
        case .camera: return 0
        case .review: return 1
        case .settings: return 2
        }
    }
}

private enum LibraryAction {
    case rename(ScanFile), newFolder, delete(ScanFile), removeFolder(String)

    var prompt: String {
        switch self {
        case .rename: return "Rename PDF"
        case .newFolder: return "New folder"
        case .delete: return "Delete this PDF permanently?"
        case .removeFolder: return "Delete this empty folder?"
        }
    }
    var destructive: Bool {
        switch self {
        case .delete, .removeFolder: return true
        default: return false
        }
    }
}

private struct FolderView: View {
    let folder: String?
    let destination: HostDestination?
    @Environment(\.scenePhase) private var phase
    @State private var listing = Listing()
    @State private var loaded = false
    @State private var query = ""
    @State private var revision = 0
    @State private var panel: Panel?
    @State private var capture: Result<VNDocumentCameraScan?, Error>?
    @State private var selection: [PhotosPickerItem] = []
    @State private var action: LibraryAction?
    @State private var name = ""
    @State private var error: String?
    @State private var busy = false
    @State private var successCount = 0

    private var visibleFolders: [String] {
        guard folder == nil else { return [] }
        return listing.folders.filter { query.isEmpty || $0.localizedStandardContains(query) }
    }

    var body: some View {
        library
            .navigationTitle(folder ?? "Scans")
            .searchable(text: $query, prompt: "Name or recognized text")
            .safeAreaInset(edge: .bottom) { captureBar }
            .toolbar {
                if folder == nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("New folder", systemImage: "folder.badge.plus") {
                            name = ""
                            action = .newFolder
                        }
                        .accessibilityIdentifier("library.newFolder")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { panel = .settings }
                        .accessibilityIdentifier("library.settings")
                }
            }
            .disabled(busy)
            .overlay { if busy { ProgressView().padding().background(.regularMaterial, in: Capsule()) } }
            .sensoryFeedback(.success, trigger: successCount)
            .onAppear { revision += 1 }
            .onChange(of: phase) { _, phase in if phase == .active { revision += 1 } }
            .task(id: LoadKey(revision: revision, query: query)) { await reload() }
            .onChange(of: selection) { _, items in
                guard !items.isEmpty else { return }
                selection = []
                perform { panel = .review(try await ReviewInput.photos(items, folder: folder)) }
            }
            .fullScreenCover(item: $panel, onDismiss: afterPanel) { item in
                switch item {
                case .camera:
                    Scanner { result in capture = result; panel = nil }.ignoresSafeArea()
                case .review(let input):
                    Review(input: input) { query = ""; successCount += 1 }
                case .settings:
                    ScannerSettings(destination: destination)
                }
            }
            .alert(action?.prompt ?? "", isPresented: Binding(
                get: { action != nil }, set: { if !$0 { action = nil } }
            ), presenting: action) { pending in
                if pending.destructive {
                    Button("Delete", role: .destructive) { apply(pending, name: name) }
                } else {
                    TextField("Name", text: $name)
                    Button("Save") { apply(pending, name: name) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .scanError($error)
    }

    @ViewBuilder private var library: some View {
        if !loaded {
            ProgressView("Opening library…")
        } else if listing.files.isEmpty && visibleFolders.isEmpty {
            if !query.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                ContentUnavailableView {
                    Label(folder == nil ? "Your first scan" : "Empty folder",
                          systemImage: folder == nil ? "doc.viewfinder" : "folder")
                } description: {
                    Text("Scan paper or import photos to make a PDF. Your documents stay on this iPhone.")
                }
            }
        } else {
            List {
                if !visibleFolders.isEmpty {
                    Section("Folders") {
                        ForEach(visibleFolders, id: \.self) { name in
                            NavigationLink(value: name) {
                                Label(name, systemImage: "folder.fill")
                            }
                            .swipeActions {
                                Button("Delete", role: .destructive) { action = .removeFolder(name) }
                            }
                        }
                    }
                }
                if !listing.files.isEmpty {
                    Section("Documents") {
                        ForEach(listing.files) { file in
                            HStack {
                                NavigationLink(value: file) {
                                    DocumentLabel(file: file, showFolder: folder == nil)
                                }
                                Menu {
                                    Button("Rename", systemImage: "pencil") {
                                        name = file.title
                                        action = .rename(file)
                                    }
                                    if !listing.folders.isEmpty {
                                        Menu("Move to", systemImage: "folder") {
                                            if file.folder != nil { Button("Scans") { move(file, to: nil) } }
                                            ForEach(listing.folders.filter { $0 != file.folder }, id: \.self) { location in
                                                Button(location) { move(file, to: location) }
                                            }
                                        }
                                    }
                                    ShareLink(item: file.url)
                                    Button("Delete", systemImage: "trash", role: .destructive) { action = .delete(file) }
                                } label: {
                                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Actions for \(file.title)")
                            }
                            .swipeActions {
                                Button("Delete", role: .destructive) { action = .delete(file) }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { revision += 1 }
        }
    }

    private var captureBar: some View {
        HStack(spacing: 12) {
            PhotosPicker(selection: $selection, selectionBehavior: .ordered, matching: .images) {
                Image(systemName: "photo.on.rectangle").font(.title3).frame(width: 48, height: 48)
            }
            .accessibilityLabel("Import photos")
            .accessibilityIdentifier("library.photos")
            .background(.regularMaterial, in: Circle())
            Button {
                perform {
                    try await Camera.check()
                    panel = .camera
                }
            } label: {
                Label("Scan document", systemImage: "doc.viewfinder")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 38)
            }
            .modifier(ScanButtonStyle())
            .accessibilityIdentifier("library.scan")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private struct LoadKey: Hashable {
        let revision: Int
        let query: String
    }

    private func reload() async {
        do {
            if !query.isEmpty { try await Task.sleep(for: .milliseconds(180)) }
            let result = try await ScanStore.shared.list(in: folder, query: query)
            try Task.checkCancellation()
            listing = result
            loaded = true
        } catch is CancellationError {
        } catch {
            loaded = true
            self.error = error.localizedDescription
        }
    }

    private func afterPanel() {
        revision += 1
        guard let result = capture else { return }
        capture = nil
        perform {
            if let scan = try result.get() {
                panel = .review(try await ScanStore.shared.stage(scan, folder: folder))
            }
        }
    }

    private func perform(_ work: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false; revision += 1 }
            do { try await work() }
            catch { self.error = error.localizedDescription }
        }
    }

    private func apply(_ pending: LibraryAction, name: String) {
        perform {
            switch pending {
            case .newFolder: try await ScanStore.shared.makeFolder(name)
            case .delete(let item): try await ScanStore.shared.delete(item)
            case .removeFolder(let name): try await ScanStore.shared.removeFolder(name)
            case .rename(let item): try await ScanStore.shared.relocate(item, title: name, folder: item.folder)
            }
            query = ""
            successCount += 1
        }
    }

    private func move(_ item: ScanFile, to location: String?) {
        perform {
            try await ScanStore.shared.relocate(item, title: item.title, folder: location)
            successCount += 1
        }
    }
}

private struct ScanButtonStyle: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
        #else
        content.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        #endif
    }
}

struct DocumentLabel: View {
    let file: ScanFile
    let showFolder: Bool
    var body: some View {
        HStack(spacing: 12) {
            PageThumbnail(page: Page(source: .pdf(file.url, 0)), width: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(file.title).font(.headline).lineLimit(2)
                Text([showFolder ? file.folder : nil,
                      file.modified.formatted(date: .abbreviated, time: .omitted),
                      ByteCountFormatter.string(fromByteCount: file.bytes, countStyle: .file)]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
