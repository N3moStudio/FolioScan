import PDFKit
import Vision
import ImageIO
import UIKit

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
final class Draft {
    private let directory: URL
    private static let base = FileManager.default.temporaryDirectory
        .appendingPathComponent("FolioScan-Drafts", isDirectory: true)

    init() throws {
        directory = Self.base.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.protectionKey: FileProtectionType.complete])
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    func store(_ data: Data) throws -> Page {
        let url = directory.appendingPathComponent(UUID().uuidString + ".jpg")
        try data.write(to: url, options: [.withoutOverwriting, .completeFileProtection])
        return Page(source: .photo(url))
    }
}

enum PageImages {
    static func decode(_ data: Data, maxPixels: Int) throws -> UIImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw ScanIssue.page }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ScanIssue.page
        }
        return UIImage(cgImage: image)
    }

    static func thumbnail(_ page: Page, limit: Int) throws -> UIImage {
        switch page.source {
        case .photo(let url):
            return try decode(Data(contentsOf: url, options: .mappedIfSafe), maxPixels: limit)
        case .pdf(let url, let index):
            guard let doc = PDFDocument(url: url), let source = doc.page(at: index) else { throw ScanIssue.page }
            return raster(source, limit: limit)
        }
    }

    static func raster(_ page: PDFPage, limit: Int) -> UIImage {
        // PDFKit applies the page's intrinsic rotation when creating a thumbnail.
        let box = page.bounds(for: .mediaBox)
        let scale = CGFloat(limit) / max(1, max(box.width, box.height))
        return page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .mediaBox)
    }
}

extension ScanStore {
    private func open(_ url: URL) throws -> PDFDocument {
        guard let doc = PDFDocument(url: url), !doc.isLocked, doc.pageCount > 0 else { throw ScanIssue.invalidPDF }
        return doc
    }

    func pages(of files: [ScanFile]) throws -> [Page] {
        try files.flatMap { file -> [Page] in
            let document = try open(file.url)
            return (0..<document.pageCount).map { Page(source: .pdf(file.url, $0)) }
        }
    }

    func importPhoto(_ data: Data, into draft: Draft) throws -> Page {
        try autoreleasepool {
            let image = try PageImages.decode(data, maxPixels: 3200)
            guard let jpeg = image.jpegData(compressionQuality: 0.91) else { throw ScanIssue.page }
            return try draft.store(jpeg)
        }
    }

    /// Editing and merging saved PDFs keep the source page content, including vector text.
    private func assembled(_ pages: [Page]) throws -> Data {
        guard !pages.isEmpty else { throw ScanIssue.page }
        var inputs: [URL: PDFDocument] = [:]
        let output = PDFDocument()
        for page in pages {
            try Task.checkCancellation()
            guard case let .pdf(url, index) = page.source else { throw ScanIssue.page }
            if inputs[url] == nil { inputs[url] = try open(url) }
            guard let copy = inputs[url]?.page(at: index)?.copy() as? PDFPage else { throw ScanIssue.page }
            copy.rotation = (copy.rotation + page.rotation) % 360
            output.insert(copy, at: output.pageCount)
        }
        guard let data = output.dataRepresentation() else { throw ScanIssue.page }
        return data
    }

    /// Stream one image per page. A JPEG-backed CGImage lets Core Graphics keep the encoded bytes.
    private func render(_ pages: [Page], jpeg: (Page) throws -> Data) throws -> Data {
        guard !pages.isEmpty else { throw ScanIssue.page }
        var failure: Error?
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        let result = renderer.pdfData { context in
            for page in pages {
                do {
                    try Task.checkCancellation()
                    try autoreleasepool {
                        let bytes = try jpeg(page)
                        guard let provider = CGDataProvider(data: bytes as CFData),
                              let cg = CGImage(jpegDataProviderSource: provider, decode: nil,
                                               shouldInterpolate: true, intent: .defaultIntent) else { throw ScanIssue.page }
                        let scale = 842 / CGFloat(max(cg.width, cg.height))
                        let width = CGFloat(cg.width) * scale
                        let height = CGFloat(cg.height) * scale
                        let swap = page.rotation % 180 != 0
                        let box = CGRect(x: 0, y: 0, width: swap ? height : width, height: swap ? width : height)
                        context.beginPage(withBounds: box, pageInfo: [:])
                        let canvas = context.cgContext
                        canvas.saveGState()
                        canvas.translateBy(x: box.midX, y: box.midY)
                        canvas.rotate(by: CGFloat(page.rotation) * .pi / 180)
                        canvas.scaleBy(x: 1, y: -1)
                        canvas.draw(cg, in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
                        canvas.restoreGState()
                    }
                } catch { failure = error; return }
            }
        }
        if let failure { throw failure }
        return result
    }

    @discardableResult
    func create(_ pages: [Page], title: String, folder: String?) throws -> ScanFile {
        let data: Data
        if let first = pages.first, case .photo = first.source {
            data = try render(pages) { page in
                guard case .photo(let url) = page.source else { throw ScanIssue.page }
                return try Data(contentsOf: url, options: .mappedIfSafe)
            }
        } else {
            data = try assembled(pages)
        }
        guard PDFDocument(data: data)?.pageCount == pages.count else { throw ScanIssue.page }
        return try save(data, title: title, folder: folder)
    }

    func split(_ file: ScanFile, after count: Int, title: String) throws {
        let all = try pages(of: [file])
        guard count > 0 && count < all.count else { throw ScanIssue.page }
        let first = try create(Array(all.prefix(count)), title: title + " 1", folder: file.folder)
        do {
            try create(Array(all.dropFirst(count)), title: title + " 2", folder: file.folder)
        } catch {
            try delete(first)
            throw error
        }
    }

    func compress(_ file: ScanFile, title: String) throws -> ScanFile {
        let doc = try open(file.url)
        let all = try pages(of: [file])
        let data = try render(all) { page in
            guard case .pdf(_, let index) = page.source, let original = doc.page(at: index),
                  let bytes = PageImages.raster(original, limit: 1320).jpegData(compressionQuality: 0.6)
            else { throw ScanIssue.page }
            return bytes
        }
        guard PDFDocument(data: data)?.pageCount == all.count else { throw ScanIssue.page }
        guard data.count < file.bytes else { throw ScanIssue.noSavings }
        return try save(data, title: title, folder: file.folder)
    }

    func recognize(_ file: ScanFile) throws -> String {
        if let cached = try text(for: file) { return cached }
        let document = try open(file.url)
        var strings: [String] = []
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            let text: String = try autoreleasepool {
                guard let page = document.page(at: index) else { throw ScanIssue.page }
                if let embedded = page.string, !embedded.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return embedded
                }
                guard let cg = PageImages.raster(page, limit: 2200).cgImage else { throw ScanIssue.page }
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.automaticallyDetectsLanguage = true
                request.usesLanguageCorrection = true
                try VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
                return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            }
            strings.append(text)
        }
        let result = strings.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else { throw ScanIssue.noText }
        try Task.checkCancellation()
        try saveText(result, for: file)
        return result
    }
}
