import Foundation

public struct PromoTranslation: Codable, Equatable, Sendable {
    public let name: String
    public let tagline: String

    public init(name: String, tagline: String) {
        self.name = name
        self.tagline = tagline
    }
}

public struct PromoApp: Codable, Identifiable, Equatable, Sendable {
    public var id: String { appId }

    public let appId: String
    public let bundleId: String
    public let appleStoreId: String
    public let appStoreUrl: String
    public let playStoreUrl: String?
    public let iconUrl: String?
    public let priority: Int
    public let isActive: Bool
    public let supportedLocales: [String]
    public let regions: [String]
    public let translations: [String: PromoTranslation]
    public let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case appId = "app_id"
        case bundleId = "bundle_id"
        case appleStoreId = "apple_store_id"
        case appStoreUrl = "app_store_url"
        case playStoreUrl = "play_store_url"
        case iconUrl = "icon_url"
        case priority
        case isActive = "is_active"
        case supportedLocales = "supported_locales"
        case regions
        case translations
        case updatedAt = "updated_at"
    }

    public init(
        appId: String,
        bundleId: String,
        appleStoreId: String,
        appStoreUrl: String,
        playStoreUrl: String? = nil,
        iconUrl: String? = nil,
        priority: Int = 100,
        isActive: Bool = true,
        supportedLocales: [String] = [],
        regions: [String] = [],
        translations: [String: PromoTranslation] = [:],
        updatedAt: String? = nil
    ) {
        self.appId = appId
        self.bundleId = bundleId
        self.appleStoreId = appleStoreId
        self.appStoreUrl = appStoreUrl
        self.playStoreUrl = playStoreUrl
        self.iconUrl = iconUrl
        self.priority = priority
        self.isActive = isActive
        self.supportedLocales = supportedLocales
        self.regions = regions
        self.translations = translations
        self.updatedAt = updatedAt
    }

    /// Returns localized name & tagline following: exact identifier (e.g. `es-MX`, `zh-Hant`) -> language code (`es`, `ko`) -> `"en"` -> first available.
    public func localizedContent(for locale: Locale = .current) -> PromoTranslation? {
        let candidates = Self.localeLookupKeys(for: locale)
        let normalizedMap = Dictionary(
            uniqueKeysWithValues: translations.map { (Self.normalizeLocaleTag($0.key), $0.value) }
        )

        for key in candidates {
            if let match = normalizedMap[key] {
                return match
            }
        }

        if let english = normalizedMap["en"] {
            return english
        }

        return translations.values.first
    }

    /// Returns true if `supportedLocales` is empty or matches the given locale (exact tag or language code).
    public func matchesLocale(_ locale: Locale = .current) -> Bool {
        if supportedLocales.isEmpty {
            return true
        }
        let normalizedSupported = Set(supportedLocales.map(Self.normalizeLocaleTag))
        let candidates = Self.localeLookupKeys(for: locale)
        return candidates.contains { normalizedSupported.contains($0) }
    }

    /// Returns true if `regions` is empty or contains the given ISO region code (case-insensitive).
    public func matchesRegion(_ regionCode: String?) -> Bool {
        if regions.isEmpty {
            return true
        }
        guard let regionCode, !regionCode.isEmpty else {
            return true
        }
        let normalizedTarget = regionCode.uppercased()
        return regions.contains { $0.uppercased() == normalizedTarget }
    }

    private static func normalizeLocaleTag(_ tag: String) -> String {
        tag.replacingOccurrences(of: "_", with: "-").lowercased()
    }

    private static func localeLookupKeys(for locale: Locale) -> [String] {
        var keys: [String] = []
        let normalizedIdentifier = normalizeLocaleTag(locale.identifier)
        if !normalizedIdentifier.isEmpty {
            keys.append(normalizedIdentifier)
        }

        let parts = normalizedIdentifier.split(separator: "-").map(String.init)
        if parts.count >= 2 {
            // e.g. zh-hant-tw -> zh-hant
            keys.append("\(parts[0])-\(parts[1])")
        }
        if let first = parts.first, !first.isEmpty {
            keys.append(first)
        }
        return keys
    }
}
