#if canImport(UIKit) && canImport(StoreKit)
import StoreKit
import UIKit

@MainActor
public final class AppStorePromoPresenter: NSObject, SKStoreProductViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    public static let shared = AppStorePromoPresenter()

    private var isPresentingStoreSheet = false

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
        guard !isPresentingStoreSheet, viewController.presentedViewController == nil else {
            return
        }
        isPresentingStoreSheet = true

        let storeVC = SKStoreProductViewController()
        storeVC.delegate = self
        storeVC.modalPresentationStyle = .pageSheet
        storeVC.presentationController?.delegate = self

        let parameters: [String: Any] = [
            SKStoreProductParameterITunesItemIdentifier: appStoreId,
        ]

        viewController.present(storeVC, animated: true)

        storeVC.loadProduct(withParameters: parameters) { [weak self, weak storeVC] loaded, _ in
            Task { @MainActor in
                guard let self, let storeVC else { return }
                if !loaded {
                    let presenter = storeVC.presentingViewController ?? storeVC
                    presenter.dismiss(animated: true) {
                        Task { @MainActor in
                            self.resetWindowFocusAndFlag()
                            if let fallbackURL {
                                self.openAppStoreURL(fallbackURL)
                            }
                        }
                    }
                }
            }
        }
    }

    public func openAppStoreURL(_ url: URL) {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    public nonisolated func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) {
        Task { @MainActor in
            let presenter = viewController.presentingViewController ?? viewController
            presenter.dismiss(animated: true) {
                Task { @MainActor in
                    self.resetWindowFocusAndFlag()
                }
            }
        }
    }

    public nonisolated func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        Task { @MainActor in
            self.resetWindowFocusAndFlag()
        }
    }

    private func resetWindowFocusAndFlag() {
        isPresentingStoreSheet = false
        DispatchQueue.main.async {
            let keyWindow = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first { $0.isKeyWindow }
            keyWindow?.endEditing(true)
            keyWindow?.makeKeyAndVisible()
        }
    }
}
#endif
