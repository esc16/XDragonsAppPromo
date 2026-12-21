#if canImport(SwiftUI) && canImport(UIKit)
import StoreKit
import SwiftUI

public struct PostActionPromoModifier: ViewModifier {
    private let trigger: Int
    private let isPro: Bool
    private let client: PromoCatalogClient
    private let frequencyGuard: PromoFrequencyGuard
    private let position: SKOverlay.Position

    @State private var isOverlayPresented = false
    @State private var presentedAppStoreId: String?

    public init(
        trigger: Int,
        isPro: Bool,
        client: PromoCatalogClient,
        frequencyGuard: PromoFrequencyGuard,
        position: SKOverlay.Position = .bottom
    ) {
        self.trigger = trigger
        self.isPro = isPro
        self.client = client
        self.frequencyGuard = frequencyGuard
        self.position = position
    }

    public func body(content: Content) -> some View {
        content
            .onChange(of: trigger) { newValue in
                guard newValue > 0 else { return }
                Task {
                    await evaluateAndPresent()
                }
            }
            .onChange(of: isPro) { newIsPro in
                if newIsPro {
                    isOverlayPresented = false
                }
            }
            .appStoreOverlay(isPresented: $isOverlayPresented) {
                SKOverlay.AppConfiguration(
                    appIdentifier: presentedAppStoreId ?? "",
                    position: position
                )
            }
    }

    @MainActor
    private func evaluateAndPresent() async {
        guard !isPro else {
            isOverlayPresented = false
            return
        }

        let eligible = await client.eligibleApps(isPro: isPro)
        guard let candidate = frequencyGuard.selectNextCandidate(from: eligible) else {
            return
        }

        frequencyGuard.recordImpression(for: candidate.appId)
        presentedAppStoreId = candidate.appleStoreId
        isOverlayPresented = true
    }
}

public extension View {
    func postActionAppPromo(
        trigger: Int,
        isPro: Bool,
        client: PromoCatalogClient,
        frequencyGuard: PromoFrequencyGuard = PromoFrequencyGuard(),
        position: SKOverlay.Position = .bottom
    ) -> some View {
        modifier(
            PostActionPromoModifier(
                trigger: trigger,
                isPro: isPro,
                client: client,
                frequencyGuard: frequencyGuard,
                position: position
            )
        )
    }
}
#endif
