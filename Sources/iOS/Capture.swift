import AVFoundation
import PhotosUI
import SwiftUI
import VisionKit

@MainActor enum Camera {
    static func check() async throws {
        let permission: CameraPermission
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: permission = .authorized
        case .notDetermined: permission = .undetermined
        case .restricted: permission = .restricted
        default: permission = .denied
        }
        switch permission.action(supported: VNDocumentCameraViewController.isSupported) {
        case .capture: return
        case .request:
            guard await AVCaptureDevice.requestAccess(for: .video) else { throw Issue.denied }
        case .explainDenial: throw Issue.denied
        case .unavailable: throw Issue.unsupported
        }
    }

    enum Issue: LocalizedError {
        case denied, unsupported
        var errorDescription: String? {
            switch self {
            case .denied: return "Allow camera access in Settings to scan documents, or import images from Photos."
            case .unsupported: return "Document scanning needs a supported iPhone. You can still import images from Photos."
            }
        }
    }
}

struct ReviewInput {
    let pages: [Page]
    let title: String
    let folder: String?
    let draft: Draft?

    static func new(_ pages: [Page], folder: String?, draft: Draft) -> Self {
        let stamp = Date.now.formatted(.iso8601).replacingOccurrences(of: ":", with: "-")
        return Self(pages: pages, title: "Scan " + stamp, folder: folder, draft: draft)
    }

    static func photos(_ selection: [PhotosPickerItem], folder: String?) async throws -> Self {
        let draft = try Draft()
        var pages: [Page] = []
        for item in selection {
            try Task.checkCancellation()
            guard let data = try await item.loadTransferable(type: Data.self) else { throw ScanIssue.page }
            pages.append(try await ScanStore.shared.importPhoto(data, into: draft))
        }
        return .new(pages, folder: folder, draft: draft)
    }
}

struct Scanner: UIViewControllerRepresentable {
    let finish: (Result<VNDocumentCameraScan?, Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }
    func updateUIViewController(_ camera: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let finish: (Result<VNDocumentCameraScan?, Error>) -> Void
        init(_ finish: @escaping (Result<VNDocumentCameraScan?, Error>) -> Void) { self.finish = finish }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            finish(.success(nil))
        }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            finish(.failure(error))
        }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            finish(.success(scan))
        }
    }
}

extension ScanStore {
    func stage(_ scan: VNDocumentCameraScan, folder: String?) throws -> ReviewInput {
        let draft = try Draft()
        var pages: [Page] = []
        for index in 0..<scan.pageCount {
            try Task.checkCancellation()
            try autoreleasepool {
                let image = scan.imageOfPage(at: index)
                guard let bytes = image.jpegData(compressionQuality: 0.94) else { throw ScanIssue.page }
                if image.imageOrientation == .up {
                    pages.append(try draft.store(bytes))
                } else {
                    pages.append(try importPhoto(bytes, into: draft))
                }
            }
        }
        guard !pages.isEmpty else { throw ScanIssue.page }
        return .new(pages, folder: folder, draft: draft)
    }
}
