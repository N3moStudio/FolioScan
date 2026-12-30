import Foundation

struct ScanFile: Hashable, Identifiable, Sendable {
    let url: URL
    let folder: String?
    let modified: Date
    let bytes: Int64
    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
}

struct Listing: Sendable {
    var folders: [String] = []
    var files: [ScanFile] = []
}

enum ScanIssue: LocalizedError {
    case name, duplicate, page, invalidPDF, emptyFolderOnly, noSavings, noText, unavailable

    var errorDescription: String? {
        switch self {
        case .name: return "Choose a short name without slashes, colons or a leading dot."
        case .duplicate: return "This name is already in use. Choose a different name."
        case .page: return "A page could not be read. Try scanning or importing it again."
        case .invalidPDF: return "This PDF is locked, empty or unreadable."
        case .emptyFolderOnly: return "Move the documents out of this folder before deleting it."
        case .noSavings: return "The original is already smaller. No copy was saved."
        case .noText: return "No text found. Try scanning in brighter light."
        case .unavailable: return "This document or folder is no longer available."
        }
    }
}

/// Serializes all library mutations. Existing Documents/Scans PDFs need no migration.
actor ScanStore {
    static let shared = ScanStore(root: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Scans", isDirectory: true))
    nonisolated let root: URL
    private let fm = FileManager.default

    init(root: URL) { self.root = root }

    private func clean(_ input: String) throws -> String {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf8.count <= 200, !name.hasPrefix("."),
              !name.contains("/"), !name.contains(":"),
              name.rangeOfCharacter(from: .controlCharacters) == nil else { throw ScanIssue.name }
        return name
    }

    private func directory(_ folder: String?) throws -> URL {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        guard let folder else { return root }
        let url = root.appendingPathComponent(try clean(folder), isDirectory: true)
        let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw ScanIssue.unavailable }
        return url
    }

    private func file(_ url: URL, folder: String?) throws -> ScanFile {
        let info = try url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey])
        guard info.isRegularFile == true else { throw ScanIssue.unavailable }
        return ScanFile(url: url, folder: folder, modified: info.contentModificationDate ?? .distantPast,
                        bytes: Int64(info.fileSize ?? 0))
    }

    func list(in folder: String? = nil, query: String = "", recursive: Bool = false) throws -> Listing {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let top = try directory(nil)
        let folders = try fm.contentsOfDirectory(at: top, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                options: .skipsHiddenFiles).filter {
            let info = try $0.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            return info.isDirectory == true && info.isSymbolicLink != true
        }.map(\.lastPathComponent).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        var locations = [folder]
        if folder == nil && (recursive || !term.isEmpty) { locations += folders.map { Optional($0) } }
        var files: [ScanFile] = []
        for location in locations {
            let urls = try fm.contentsOfDirectory(at: directory(location), includingPropertiesForKeys:
                [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey], options: .skipsHiddenFiles)
            for url in urls where url.pathExtension.lowercased() == "pdf" {
                try Task.checkCancellation()
                let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true else { continue }
                let item = try file(url, folder: location)
                if term.isEmpty || item.title.localizedStandardContains(term) ||
                    ((try? text(for: item))?.localizedStandardContains(term) == true) {
                    files.append(item)
                }
            }
        }
        return Listing(folders: folders, files: files.sorted { $0.modified > $1.modified })
    }

    func makeFolder(_ name: String) throws {
        let dir = try directory(nil).appendingPathComponent(clean(name), isDirectory: true)
        guard !fm.fileExists(atPath: dir.path) else { throw ScanIssue.duplicate }
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
    }

    func removeFolder(_ name: String) throws {
        let dir = try directory(name)
        guard try fm.contentsOfDirectory(atPath: dir.path).isEmpty else { throw ScanIssue.emptyFolderOnly }
        try fm.removeItem(at: dir)
    }

    private func target(title: String, folder: String?) throws -> URL {
        var name = try clean(title)
        if name.lowercased().hasSuffix(".pdf") { name = try clean(String(name.dropLast(4))) }
        let url = try directory(folder).appendingPathComponent(name + ".pdf")
        guard !fm.fileExists(atPath: url.path), !fm.fileExists(atPath: index(url).path) else {
            throw ScanIssue.duplicate
        }
        return url
    }

    @discardableResult
    func save(_ data: Data, title: String, folder: String?) throws -> ScanFile {
        let url = try target(title: title, folder: folder)
        try data.write(to: url, options: [.withoutOverwriting, .completeFileProtection])
        return try file(url, folder: folder)
    }

    func relocate(_ item: ScanFile, title: String, folder: String?) throws {
        if title == item.title, folder == item.folder { return }
        let dest = try target(title: title, folder: folder)
        let oldIndex = index(item.url)
        try fm.moveItem(at: item.url, to: dest)
        if fm.fileExists(atPath: oldIndex.path) {
            do { try fm.moveItem(at: oldIndex, to: index(dest)) }
            catch {
                try fm.moveItem(at: dest, to: item.url)
                throw error
            }
        }
    }

    func delete(_ item: ScanFile) throws {
        let sidecar = index(item.url)
        if fm.fileExists(atPath: sidecar.path) { try fm.removeItem(at: sidecar) }
        try fm.removeItem(at: item.url)
    }

    private func index(_ url: URL) -> URL {
        url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".txt")
    }

    func text(for item: ScanFile) throws -> String? {
        let path = index(item.url)
        guard fm.fileExists(atPath: path.path) else { return nil }
        return try String(contentsOf: path, encoding: .utf8)
    }

    func saveText(_ text: String, for item: ScanFile) throws {
        guard try file(item.url, folder: item.folder) == item else { throw ScanIssue.unavailable }
        try Data(text.utf8).write(to: index(item.url), options: [.atomic, .completeFileProtection])
    }
}
