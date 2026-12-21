import Foundation

public final class PromoFrequencyGuard {
    private let userDefaults: UserDefaults
    private let globalCooldown: TimeInterval
    private let perAppCooldown: TimeInterval
    private let now: () -> Date

    private var hasShownInCurrentSession = false

    private enum Keys {
        static let lastGlobalImpression = "xdragons_promo_last_global_impression"
        static let perAppImpressions = "xdragons_promo_per_app_impressions"
    }

    public init(
        userDefaults: UserDefaults = .standard,
        globalCooldown: TimeInterval = 48 * 60 * 60,
        perAppCooldown: TimeInterval = 7 * 24 * 60 * 60,
        now: @escaping () -> Date = Date.init
    ) {
        self.userDefaults = userDefaults
        self.globalCooldown = globalCooldown
        self.perAppCooldown = perAppCooldown
        self.now = now
    }

    public func canShowOverlay(for appId: String) -> Bool {
        if hasShownInCurrentSession {
            return false
        }

        let currentDate = now()

        if let lastGlobalTimestamp = userDefaults.object(forKey: Keys.lastGlobalImpression) as? TimeInterval {
            let elapsed = currentDate.timeIntervalSince1970 - lastGlobalTimestamp
            if elapsed < globalCooldown {
                return false
            }
        }

        let perAppMap = userDefaults.dictionary(forKey: Keys.perAppImpressions) as? [String: TimeInterval] ?? [:]
        if let lastAppTimestamp = perAppMap[appId] {
            let elapsed = currentDate.timeIntervalSince1970 - lastAppTimestamp
            if elapsed < perAppCooldown {
                return false
            }
        }

        return true
    }

    public func selectNextCandidate(from apps: [PromoApp]) -> PromoApp? {
        apps.first { canShowOverlay(for: $0.appId) }
    }

    public func recordImpression(for appId: String) {
        hasShownInCurrentSession = true
        let timestamp = now().timeIntervalSince1970

        userDefaults.set(timestamp, forKey: Keys.lastGlobalImpression)

        var perAppMap = userDefaults.dictionary(forKey: Keys.perAppImpressions) as? [String: TimeInterval] ?? [:]
        perAppMap[appId] = timestamp
        userDefaults.set(perAppMap, forKey: Keys.perAppImpressions)
    }

    public func reset() {
        hasShownInCurrentSession = false
        userDefaults.removeObject(forKey: Keys.lastGlobalImpression)
        userDefaults.removeObject(forKey: Keys.perAppImpressions)
    }
}
