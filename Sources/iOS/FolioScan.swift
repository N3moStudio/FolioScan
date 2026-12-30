import SwiftUI
import UIKit

struct HostDestination {
    enum Kind { case demonstration, instagram }
    let kind: Kind
    let makeView: @MainActor () -> AnyView
}

/// The host owns its account and navigation. Only a native view crosses this boundary.
public struct FolioScanHome: View {
    private let destination: HostDestination?

    public init() { destination = nil }

    public init<Content: View>(@ViewBuilder instagram: @escaping @MainActor () -> Content) {
        destination = HostDestination(kind: .instagram) { AnyView(instagram()) }
    }

    private init(destination: HostDestination) { self.destination = destination }

    public static func demonstration<Content: View>(@ViewBuilder content: @escaping @MainActor () -> Content) -> Self {
        Self(destination: HostDestination(kind: .demonstration) { AnyView(content()) })
    }

    public var body: some View {
        LibraryView(destination: destination)
            .task { await Task.detached(priority: .utility) { Draft.prepare() }.value }
            .tint(Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 0.24, green: 0.89, blue: 0.76, alpha: 1)
                    : UIColor(red: 0.00, green: 0.40, blue: 0.35, alpha: 1)
            }))
    }
}

/// Present the returned controller full-screen, or install it as the scene root.
@MainActor @objc(FSFolioScan)
public final class FolioScanController: NSObject {
    @objc public static func scanner() -> UIViewController {
        controller(FolioScanHome())
    }

    @objc(scannerWithInstagramProvider:)
    public static func scanner(instagramProvider: @escaping () -> UIViewController) -> UIViewController {
        controller(FolioScanHome(instagram: { NativeController(make: instagramProvider) }))
    }

    private static func controller(_ home: FolioScanHome) -> UIViewController {
        let host = UIHostingController(rootView: home)
        host.modalPresentationStyle = .fullScreen
        return host
    }
}

private struct NativeController: UIViewControllerRepresentable {
    let make: () -> UIViewController
    func makeUIViewController(context: Context) -> UIViewController { make() }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
