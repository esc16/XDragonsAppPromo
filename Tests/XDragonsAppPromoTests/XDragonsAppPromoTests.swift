import XCTest
@testable import XDragonsAppPromo

final class XDragonsAppPromoTests: XCTestCase {
    private var testDefaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "XDragonsAppPromoTests.\(UUID().uuidString)"
        testDefaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        testDefaults.removePersistentDomain(forName: suiteName)
        testDefaults = nil
        super.tearDown()
    }

    private func makeApp(
        appId: String,
        bundleId: String,
        priority: Int = 100,
        isActive: Bool = true,
        supportedLocales: [String] = [],
        regions: [String] = [],
        translations: [String: PromoTranslation] = [
            "en": PromoTranslation(name: "App EN", tagline: "Tagline EN"),
        ]
    ) -> PromoApp {
        PromoApp(
            appId: appId,
            bundleId: bundleId,
            appleStoreId: "1234567890",
            appStoreUrl: "https://apps.apple.com/app/id1234567890",
            priority: priority,
            isActive: isActive,
            supportedLocales: supportedLocales,
            regions: regions,
            translations: translations
        )
    }

    func testSelfBundleIdIsExcluded() {
        let apps = [
            makeApp(appId: "string_master", bundleId: "com.dragons.tennisstringmaster"),
            makeApp(appId: "tipbook", bundleId: "com.dragons.tipbook"),
        ]

        let filtered = PromoCatalogClient.filterAndSort(
            apps: apps,
            isPro: false,
            currentBundleId: "com.dragons.tennisstringmaster",
            locale: Locale(identifier: "en_US"),
            regionCode: "US"
        )

        XCTAssertEqual(filtered.map(\.appId), ["tipbook"])
    }

    func testIsProHidesAllAppsAndBlocksCandidate() {
        let apps = [
            makeApp(appId: "tipbook", bundleId: "com.dragons.tipbook"),
        ]

        let filtered = PromoCatalogClient.filterAndSort(
            apps: apps,
            isPro: true,
            currentBundleId: "com.dragons.tennisstringmaster",
            locale: Locale(identifier: "en_US"),
            regionCode: "US"
        )

        XCTAssertTrue(filtered.isEmpty)

        let guardInstance = PromoFrequencyGuard(userDefaults: testDefaults)
        XCTAssertNil(guardInstance.selectNextCandidate(from: filtered))
    }

    func testLocaleFallbackOrderAndRegionFiltering() {
        let app = makeApp(
            appId: "glucolens",
            bundleId: "com.dragons.glucolens",
            supportedLocales: ["es", "en"],
            regions: ["US", "MX"],
            translations: [
                "en": PromoTranslation(name: "GlucoLens", tagline: "English tagline"),
                "es": PromoTranslation(name: "GlucoLens ES", tagline: "Spanish tagline"),
            ]
        )

        // Exact region + language fallback: es-MX -> es
        XCTAssertEqual(app.localizedContent(for: Locale(identifier: "es_MX"))?.tagline, "Spanish tagline")
        // Unsupported language -> en fallback
        XCTAssertEqual(app.localizedContent(for: Locale(identifier: "fr_FR"))?.tagline, "English tagline")

        // Region match vs mismatch
        XCTAssertTrue(app.matchesRegion("us"))
        XCTAssertFalse(app.matchesRegion("KR"))

        let koreanApps = PromoCatalogClient.filterAndSort(
            apps: [app],
            isPro: false,
            currentBundleId: "com.dragons.tennisstringmaster",
            locale: Locale(identifier: "ko_KR"),
            regionCode: "KR"
        )
        XCTAssertTrue(koreanApps.isEmpty)
    }

    func testFrequencyGuardCooldownsAndMaxOnePerSession() {
        var currentDate = Date(timeIntervalSince1970: 1_700_000_000)
        let guardSession1 = PromoFrequencyGuard(
            userDefaults: testDefaults,
            globalCooldown: 48 * 3600,
            perAppCooldown: 7 * 24 * 3600,
            now: { currentDate }
        )

        let appA = makeApp(appId: "app_a", bundleId: "com.dragons.appa", priority: 10)
        let appB = makeApp(appId: "app_b", bundleId: "com.dragons.appb", priority: 20)

        XCTAssertEqual(guardSession1.selectNextCandidate(from: [appA, appB])?.appId, "app_a")
        guardSession1.recordImpression(for: "app_a")

        // Same session: blocked even for appB
        XCTAssertNil(guardSession1.selectNextCandidate(from: [appA, appB]))

        // New session within 48h global cooldown: still blocked
        currentDate = currentDate.addingTimeInterval(24 * 3600)
        let guardSession2 = PromoFrequencyGuard(
            userDefaults: testDefaults,
            globalCooldown: 48 * 3600,
            perAppCooldown: 7 * 24 * 3600,
            now: { currentDate }
        )
        XCTAssertNil(guardSession2.selectNextCandidate(from: [appA, appB]))

        // After 48h global cooldown (72h elapsed): appA still in 7d per-app cooldown, appB is eligible
        currentDate = currentDate.addingTimeInterval(48 * 3600)
        let guardSession3 = PromoFrequencyGuard(
            userDefaults: testDefaults,
            globalCooldown: 48 * 3600,
            perAppCooldown: 7 * 24 * 3600,
            now: { currentDate }
        )
        XCTAssertEqual(guardSession3.selectNextCandidate(from: [appA, appB])?.appId, "app_b")

        // After 7d per-app cooldown: appA is eligible again
        currentDate = currentDate.addingTimeInterval(5 * 24 * 3600)
        XCTAssertEqual(guardSession3.selectNextCandidate(from: [appA, appB])?.appId, "app_a")
    }
}
