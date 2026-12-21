import Foundation

public final class PromoCatalogClient {
    private let supabaseURL: URL
    private let anonKey: String
    private let session: URLSession
    private let userDefaults: UserDefaults
    private let cacheKey: String

    public init(
        supabaseURL: URL,
        anonKey: String,
        session: URLSession = .shared,
        userDefaults: UserDefaults = .standard,
        cacheKey: String = "xdragons_app_promo_catalog_cache"
    ) {
        self.supabaseURL = supabaseURL
        self.anonKey = anonKey
        self.session = session
        self.userDefaults = userDefaults
        self.cacheKey = cacheKey
    }

    /// Fetches active promo apps from Supabase REST API, falling back to cached JSON on network/decoding failure.
    public func fetchCatalog() async -> [PromoApp] {
        var components = URLComponents(
            url: supabaseURL.appendingPathComponent("rest/v1/app_promo"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "is_active", value: "eq.true"),
            URLQueryItem(name: "order", value: "priority.asc"),
        ]

        guard let requestURL = components?.url else {
            return loadCachedCatalog()
        }

        var request = URLRequest(url: requestURL)
        request.httpMethod = "GET"
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 10

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  (200...299).contains(httpResponse.statusCode) else {
                return loadCachedCatalog()
            }

            let decoded = try JSONDecoder().decode([PromoApp].self, from: data)
            userDefaults.set(data, forKey: cacheKey)
            return decoded
        } catch {
            return loadCachedCatalog()
        }
    }

    /// Returns filtered & sorted promo apps for display.
    /// - Returns `[]` immediately when `isPro == true`.
    public func eligibleApps(
        isPro: Bool,
        currentBundleId: String = Bundle.main.bundleIdentifier ?? "",
        locale: Locale = .current,
        regionCode: String? = PromoCatalogClient.defaultRegionCode(for: .current)
    ) async -> [PromoApp] {
        if isPro {
            return []
        }

        let allApps = await fetchCatalog()
        return Self.filterAndSort(
            apps: allApps,
            isPro: isPro,
            currentBundleId: currentBundleId,
            locale: locale,
            regionCode: regionCode
        )
    }

    public static func filterAndSort(
        apps: [PromoApp],
        isPro: Bool,
        currentBundleId: String,
        locale: Locale = .current,
        regionCode: String? = defaultRegionCode(for: .current)
    ) -> [PromoApp] {
        if isPro {
            return []
        }

        let filtered = apps.filter { app in
            app.isActive
                && app.bundleId != currentBundleId
                && app.matchesRegion(regionCode)
        }

        return filtered.sorted { lhs, rhs in
            let lhsLocaleMatch = lhs.matchesLocale(locale)
            let rhsLocaleMatch = rhs.matchesLocale(locale)
            if lhsLocaleMatch != rhsLocaleMatch {
                return lhsLocaleMatch && !rhsLocaleMatch
            }
            if lhs.priority != rhs.priority {
                return lhs.priority < rhs.priority
            }
            return lhs.appId < rhs.appId
        }
    }

    public static func defaultRegionCode(for locale: Locale) -> String? {
        if #available(iOS 16.0, macOS 13.0, *) {
            return locale.region?.identifier
        } else {
            return (locale as NSLocale).object(forKey: .countryCode) as? String
        }
    }

    private func loadCachedCatalog() -> [PromoApp] {
        guard let data = userDefaults.data(forKey: cacheKey) else {
            return []
        }
        return (try? JSONDecoder().decode([PromoApp].self, from: data)) ?? []
    }
}
