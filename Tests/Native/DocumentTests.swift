import PDFKit
import Vision
import XCTest
@testable import FolioScanKit

final class DocumentTests: XCTestCase {
    private func store() -> ScanStore {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return ScanStore(root: root)
    }

    private func fixture(_ message: String) throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 480, height: 600)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 480, height: 600))
            (message as NSString).draw(at: CGPoint(x: 30, y: 90),
                withAttributes: [.font: UIFont.systemFont(ofSize: 50), .foregroundColor: UIColor.black])
        }
        return try XCTUnwrap(image.jpegData(compressionQuality: 0.95))
    }

    @MainActor func testImportMemoryWarningSaveReopenAndDelete() async throws {
        let library = store()
        let draft = try Draft()
        let one = try await library.importPhoto(fixture("Folio"), into: draft)
        var two = try await library.importPhoto(fixture("Second"), into: draft)
        two.rotate()
        NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        let file = try await library.create([two, one], title: "Pages", folder: nil)
        let reopened = try XCTUnwrap(PDFDocument(url: file.url))
        XCTAssertEqual(reopened.pageCount, 2)
        let box = try XCTUnwrap(reopened.page(at: 0)).bounds(for: .mediaBox)
        XCTAssertGreaterThan(box.width, box.height)
        let fresh = ScanStore(root: library.root)
        let listing = try await fresh.list()
        XCTAssertEqual(listing.files.first?.title, "Pages")
        try await fresh.delete(file)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
    }

    @MainActor func testMergeReorderRotateDeleteAndSplit() async throws {
        let library = store()
        let draft = try Draft()
        let page = try draft.store(fixture("Original"))
        let a = try await library.create([page, page], title: "A", folder: nil)
        let b = try await library.create([page], title: "B", folder: nil)
        var pages = try await library.pages(of: [a, b])
        XCTAssertEqual(pages.count, 3)
        pages.remove(at: 1)
        pages.reverse()
        pages[0].rotate()
        let copy = try await library.create(pages, title: "Merged", folder: nil)
        let merged = try XCTUnwrap(PDFDocument(url: copy.url))
        XCTAssertEqual(merged.pageCount, 2)
        XCTAssertEqual(merged.page(at: 0)?.rotation, 90)
        try await library.split(copy, after: 1, title: "Part")
        let listing = try await library.list()
        let parts = listing.files.filter { $0.title.hasPrefix("Part") }
        XCTAssertEqual(parts.count, 2)
        for part in parts { XCTAssertEqual(PDFDocument(url: part.url)?.pageCount, 1) }
        XCTAssertEqual(PDFDocument(url: a.url)?.page(at: 0)?.rotation, 0)
        try await library.delete(try XCTUnwrap(parts.first { $0.title == "Part 1" }))
        do {
            try await library.split(copy, after: 1, title: "Part")
            XCTFail("Duplicate split should fail")
        } catch ScanIssue.duplicate {}
        let after = try await library.list()
        XCTAssertFalse(after.files.contains { $0.title == "Part 1" })
    }

    @MainActor func testCompressionKeepsOriginal() async throws {
        let library = store()
        let draft = try Draft()
        let jpeg = try fixture("Invoice")
        let original = try await library.create([draft.store(jpeg)], title: "Original", folder: nil)
        let before = try Data(contentsOf: original.url)
        do {
            let small = try await library.compress(original, title: "Compact")
            XCTAssertLessThan(small.bytes, original.bytes)
            XCTAssertEqual(PDFDocument(url: small.url)?.pageCount, 1)
        } catch ScanIssue.noSavings {
            let files = try await library.list()
            XCTAssertEqual(files.files.count, 1)
        }
        XCTAssertEqual(try Data(contentsOf: original.url), before)
    }

    @MainActor func testRecognizedTextSavedForSearch() async throws {
        let library = store()
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 500, height: 600))
        let data = renderer.pdfData { context in
            context.beginPage()
            ("Invoice" as NSString).draw(at: CGPoint(x: 20, y: 50), withAttributes: [.font: UIFont.systemFont(ofSize: 48)])
        }
        let file = try await library.save(data, title: "March", folder: nil)
        let text = try await library.recognize(file)
        XCTAssertTrue(text.contains("Invoice"))
        let hits = try await library.list(query: "invoice")
        XCTAssertEqual(hits.files.map(\.title), ["March"])
    }
}

extension DocumentTests {
    @MainActor func testVisionOnImageOnlyPDF() async throws {
        let library = store()
        let draft = try Draft()
        let image = try draft.store(fixture("INVOICE 123"))
        let file = try await library.create([image], title: "OCR", folder: nil)
        let text: String
        do {
            text = try await library.recognize(file)
        } catch let error as NSError where error.domain == VNErrorDomain && error.code == VNErrorCode.unsupportedRevision.rawValue {
            throw XCTSkip("This runtime does not implement the Vision operation.")
        }
        XCTAssertTrue(text.localizedCaseInsensitiveContains("invoice"))
    }
}
