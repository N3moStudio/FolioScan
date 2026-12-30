import Foundation

struct Page: Identifiable, Sendable {
    enum Source: Hashable, Sendable {
        case photo(URL)
        case pdf(URL, Int)
    }
    let id = UUID()
    let source: Source
    var rotation = 0
    mutating func rotate() { rotation = (rotation + 90) % 360 }
}

/// A review owns only URLs. Its full-resolution pages never become an array of UIImages.
final class Draft: Sendable {
    private let directory: URL
    // Lazy initialization runs once per process, before any scene creates a draft.
    // Only this app-owned scratch directory is purged after an interrupted review.
    private static let base: URL = {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FolioScan-Drafts", isDirectory: true)
        #if os(iOS)
        try? FileManager.default.removeItem(at: directory)
        #endif
        return directory
    }()

    static func prepare() { _ = base }

    init() throws {
        directory = Self.base.appendingPathComponent(UUID().uuidString, isDirectory: true)
        #if os(iOS)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.protectionKey: FileProtectionType.complete])
        #else
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #endif
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    func store(_ data: Data) throws -> Page {
        let url = directory.appendingPathComponent(UUID().uuidString + ".jpg")
        try data.write(to: url, options: [.withoutOverwriting, .completeFileProtection])
        return Page(source: .photo(url))
    }
}
