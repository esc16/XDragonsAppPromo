#if canImport(UIKit) && canImport(StoreKit)
import StoreKit
import UIKit

@MainActor
public final class AppStorePromoPresenter: NSObject, SKStoreProductViewControllerDelegate {
    public static let shared = AppStorePromoPresenter()

    private override init() {
        super.init()
    }

    public func presentOverlay(
        appStoreId: String,
        position: SKOverlay.Position = .bottom,
        in scene: UIWindowScene
    ) {
        let configuration = SKOverlay.AppConfiguration(
            appIdentifier: appStoreId,
            position: position
        )
        let overlay = SKOverlay(configuration: configuration)
        overlay.present(in: scene)
    }

    public func dismissOverlay(in scene: UIWindowScene) {
        SKOverlay.dismiss(in: scene)
    }

    public func presentStoreSheet(
        appStoreId: String,
        fallbackURL: URL?,
        from viewController: UIViewController
    ) {
        let storeVC = SKStoreProductViewController()
        storeVC.delegate = self

        let parameters: [String: Any] = [
            SKStoreProductParameterITunesItemIdentifier: appStoreId,
        ]

        storeVC.loadProduct(withParameters: parameters) { [weak self, weak viewController] loaded, _ in
            Task { @MainActor in
                guard let viewController else { return }
                if loaded {
                    viewController.present(storeVC, animated: true)
                } else if let fallbackURL {
                    self?.openAppStoreURL(fallbackURL)
                }
            }
        }
    }

    public func openAppStoreURL(_ url: URL) {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    public nonisolated func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) {
        Task { @MainActor in
            viewController.dismiss(animated: true)
        }
    }
}
#endif
