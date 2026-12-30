import XCTest
@testable import FolioScanKit

final class StoreTests: XCTestCase {
    private func library() -> ScanStore {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return ScanStore(root: root)
    }

    func testReopenMoveSearchRenameDelete() async throws {
        let first = library()
        let bytes = Data("fixture".utf8)
        let original = try await first.save(bytes, title: "Tax.pdf", folder: nil)
        XCTAssertEqual(original.title, "Tax")
        try await first.makeFolder("Receipts")
        try await first.saveText("Café supplies", for: original)
        try await first.relocate(original, title: "March", folder: "Receipts")
        let reopened = ScanStore(root: first.root)
        let top = try await reopened.list()
        XCTAssertEqual(top.folders, ["Receipts"])
        XCTAssertTrue(top.files.isEmpty)
        let byTitle = try await reopened.list(query: "mar")
        let byText = try await reopened.list(query: "supplies")
        XCTAssertEqual(byTitle.files, byText.files)
        let found = try XCTUnwrap(byText.files.first)
        XCTAssertEqual(try Data(contentsOf: found.url), bytes)
        do {
            try await reopened.removeFolder("Receipts")
            XCTFail("Nonempty folder deleted")
        } catch ScanIssue.emptyFolderOnly {}
        try await reopened.delete(found)
        try await reopened.removeFolder("Receipts")
        let empty = try await reopened.list(recursive: true)
        XCTAssertTrue(empty.files.isEmpty && empty.folders.isEmpty)
    }

    func testNamesAndNoOverwrite() async throws {
        let store = library()
        for name in [".", "..", " ", "a/b", "a:b", ".pdf", String(repeating: "é", count: 101)] {
            do {
                try await store.save(Data(), title: name, folder: nil)
                XCTFail("Accepted invalid name")
            } catch ScanIssue.name {}
        }
        let first = try await store.save(Data([1]), title: "Scan", folder: nil)
        do {
            try await store.save(Data([2]), title: " Scan ", folder: nil)
            XCTFail("Overwrote existing file")
        } catch ScanIssue.duplicate {}
        XCTAssertEqual(try Data(contentsOf: first.url), Data([1]))
    }

    func testLegacyPDFDiscovered() async throws {
        let store = library()
        _ = try await store.list()
        let url = store.root.appendingPathComponent("Legacy.PDF")
        try Data("prior scan".utf8).write(to: url)
        let result = try await store.list()
        XCTAssertEqual(result.files.map(\.title), ["Legacy"])
    }
}

extension StoreTests {
    func testDiskBackedReviewRotationOrderAndCleanup() throws {
        var review: Draft? = try Draft()
        let first = try XCTUnwrap(review).store(Data([1]))
        let second = try XCTUnwrap(review).store(Data([2]))
        var pages = [first, second]
        pages.reverse()
        pages[0].rotate()
        XCTAssertEqual(pages[0].rotation, 90)
        for _ in 0..<3 { pages[0].rotate() }
        XCTAssertEqual(pages[0].rotation, 0)
        pages.removeLast()
        XCTAssertEqual(pages.first?.id, second.id)
        guard case .photo(let url) = second.source else { return XCTFail("Expected a staged image") }
        XCTAssertEqual(try Data(contentsOf: url), Data([2]))
        review = nil
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testFailedMoveLeavesOriginalAndSearchIndex() async throws {
        let store = library()
        let original = try await store.save(Data([1]), title: "Original", folder: nil)
        try await store.saveText("Stays here", for: original)
        try await store.makeFolder("Archive")
        try await store.save(Data([2]), title: "Original", folder: "Archive")
        do {
            try await store.relocate(original, title: "Original", folder: "Archive")
            XCTFail("Should not overwrite a file in another folder")
        } catch ScanIssue.duplicate {}
        let found = try await store.list(query: "stays")
        XCTAssertEqual(found.files.map(\.url), [original.url])
        XCTAssertEqual(try Data(contentsOf: original.url), Data([1]))
    }
}
