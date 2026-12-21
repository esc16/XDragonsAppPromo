#if canImport(SwiftUI) && canImport(UIKit)
import StoreKit
import SwiftUI
import UIKit

public enum PostActionPromoStyle {
    case overlay(position: SKOverlay.Position = .bottom)
    case sheet(
        title: String,
        subtitle: String,
        ctaTitle: String = "Check it out",
        dismissTitle: String = "Maybe later"
    )
}

public struct PostActionPromoModifier: ViewModifier {
    private let trigger: Int
    private let isPro: Bool
    private let client: PromoCatalogClient
    private let frequencyGuard: PromoFrequencyGuard
    private let style: PostActionPromoStyle
    private let locale: Locale

    @State private var isOverlayPresented = false
    @State private var presentedApp: PromoApp?

    public init(
        trigger: Int,
        isPro: Bool,
        client: PromoCatalogClient,
        frequencyGuard: PromoFrequencyGuard,
        style: PostActionPromoStyle = .overlay(),
        locale: Locale = .current
    ) {
        self.trigger = trigger
        self.isPro = isPro
        self.client = client
        self.frequencyGuard = frequencyGuard
        self.style = style
        self.locale = locale
    }

    public func body(content: Content) -> some View {
        baseContent(content)
            .onChange(of: trigger) { newValue in
                guard newValue > 0 else { return }
                Task {
                    await evaluateAndPresent()
                }
            }
            .onChange(of: isPro) { newIsPro in
                if newIsPro {
                    isOverlayPresented = false
                    presentedApp = nil
                }
            }
    }

    @ViewBuilder
    private func baseContent(_ content: Content) -> some View {
        switch style {
        case .overlay(let position):
            content.appStoreOverlay(isPresented: $isOverlayPresented) {
                SKOverlay.AppConfiguration(
                    appIdentifier: presentedApp?.appleStoreId ?? "",
                    position: position
                )
            }
        case .sheet(let title, let subtitle, let ctaTitle, let dismissTitle):
            content.sheet(item: $presentedApp) { app in
                PostActionPromoSheetView(
                    app: app,
                    locale: locale,
                    title: title,
                    subtitle: subtitle,
                    ctaTitle: ctaTitle,
                    dismissTitle: dismissTitle,
                    onOpenStore: {
                        presentedApp = nil
                        openStore(for: app)
                    },
                    onDismiss: {
                        presentedApp = nil
                    }
                )
            }
        }
    }

    @MainActor
    private func evaluateAndPresent() async {
        guard !isPro else {
            isOverlayPresented = false
            presentedApp = nil
            return
        }

        let eligible = await client.eligibleApps(isPro: isPro, locale: locale)
        guard let candidate = frequencyGuard.selectNextCandidate(from: eligible) else {
            return
        }

        frequencyGuard.recordImpression(for: candidate.appId)
        presentedApp = candidate
        if case .overlay = style {
            isOverlayPresented = true
        }
    }

    @MainActor
    private func openStore(for app: PromoApp) {
        let fallbackURL = URL(string: app.appStoreUrl)
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let keyWindow = scenes
            .first { $0.activationState == .foregroundActive }?
            .windows
            .first { $0.isKeyWindow }
            ?? scenes.first?.windows.first { $0.isKeyWindow }

        var topVC = keyWindow?.rootViewController
        while let presented = topVC?.presentedViewController {
            topVC = presented
        }

        if let topVC {
            AppStorePromoPresenter.shared.presentStoreSheet(
                appStoreId: app.appleStoreId,
                fallbackURL: fallbackURL,
                from: topVC
            )
        } else if let fallbackURL {
            AppStorePromoPresenter.shared.openAppStoreURL(fallbackURL)
        }
    }
}

private struct PostActionPromoSheetView: View {
    let app: PromoApp
    let locale: Locale
    let title: String
    let subtitle: String
    let ctaTitle: String
    let dismissTitle: String
    let onOpenStore: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        sheetContent
            .modifier(CompactDetentModifier())
    }

    private var sheetContent: some View {
        let localized = app.localizedContent(for: locale)

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 12) {
                appIcon(urlString: app.iconUrl)

                VStack(alignment: .leading, spacing: 2) {
                    Text(localized?.name ?? app.appId)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if let tagline = localized?.tagline, !tagline.isEmpty {
                        Text(tagline)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                Spacer()
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(spacing: 12) {
                Button(dismissTitle, action: onDismiss)
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)

                Button(ctaTitle, action: onOpenStore)
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(20)
    }

    @ViewBuilder
    private func appIcon(urlString: String?) -> some View {
        if let urlString, let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                default:
                    placeholderIcon
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            placeholderIcon
                .frame(width: 48, height: 48)
        }
    }

    private var placeholderIcon: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.accentColor.opacity(0.15))
            .overlay(
                Image(systemName: "app.badge")
                    .foregroundStyle(.tint)
            )
    }
}

private struct CompactDetentModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content
                .presentationDetents([.height(270)])
                .presentationDragIndicator(.visible)
        } else {
            content
        }
    }
}

public extension View {
    func postActionAppPromo(
        trigger: Int,
        isPro: Bool,
        client: PromoCatalogClient,
        frequencyGuard: PromoFrequencyGuard = PromoFrequencyGuard(),
        style: PostActionPromoStyle = .overlay(),
        locale: Locale = .current
    ) -> some View {
        modifier(
            PostActionPromoModifier(
                trigger: trigger,
                isPro: isPro,
                client: client,
                frequencyGuard: frequencyGuard,
                style: style,
                locale: locale
            )
        )
    }

    func postActionAppPromo(
        trigger: Int,
        isPro: Bool,
        client: PromoCatalogClient,
        frequencyGuard: PromoFrequencyGuard = PromoFrequencyGuard(),
        position: SKOverlay.Position
    ) -> some View {
        modifier(
            PostActionPromoModifier(
                trigger: trigger,
                isPro: isPro,
                client: client,
                frequencyGuard: frequencyGuard,
                style: .overlay(position: position)
            )
        )
    }
}
#endif
