#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit

public struct ProfilePromoSectionView: View {
    private let isPro: Bool
    private let client: PromoCatalogClient
    private let title: String
    private let subtitle: String?
    private let locale: Locale

    @State private var apps: [PromoApp] = []
    @State private var hasLoaded = false

    public init(
        isPro: Bool,
        client: PromoCatalogClient,
        title: String = "Built by an Indie Dev",
        subtitle: String? = nil,
        locale: Locale = .current
    ) {
        self.isPro = isPro
        self.client = client
        self.title = title
        self.subtitle = subtitle
        self.locale = locale
    }

    public var body: some View {
        Group {
            if !isPro && !apps.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)

                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 4)

                    ForEach(apps) { app in
                        promoCard(for: app)
                    }
                }
            }
        }
        .task(id: isPro) {
            if isPro {
                apps = []
                return
            }
            guard !hasLoaded || apps.isEmpty else { return }
            apps = await client.eligibleApps(isPro: isPro, locale: locale)
            hasLoaded = true
        }
    }

    @ViewBuilder
    private func promoCard(for app: PromoApp) -> some View {
        let localized = app.localizedContent(for: locale)
        Button {
            openStore(for: app)
        } label: {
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

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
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
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            placeholderIcon
                .frame(width: 44, height: 44)
        }
    }

    private var placeholderIcon: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.accentColor.opacity(0.15))
            .overlay(
                Image(systemName: "app.badge")
                    .foregroundStyle(.tint)
            )
    }

    private func openStore(for app: PromoApp) {
        let fallbackURL = URL(string: app.appStoreUrl)
        guard let rootVC = topViewController() else {
            if let fallbackURL {
                AppStorePromoPresenter.shared.openAppStoreURL(fallbackURL)
            }
            return
        }
        AppStorePromoPresenter.shared.presentStoreSheet(
            appStoreId: app.appleStoreId,
            fallbackURL: fallbackURL,
            from: rootVC
        )
    }

    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let keyWindow = scenes
            .first { $0.activationState == .foregroundActive }?
            .windows
            .first { $0.isKeyWindow }
            ?? scenes.first?.windows.first { $0.isKeyWindow }

        var current = keyWindow?.rootViewController
        while let presented = current?.presentedViewController {
            current = presented
        }
        return current
    }
}
#endif
