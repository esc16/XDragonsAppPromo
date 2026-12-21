# XDragonsAppPromo — SwiftUI 앱 연동 상세 가이드

> 패키지만 추가해 둔 앱(예: TipLog 등)에 **앱 카탈로그 Fetch + 노출 UI + Post-Action `SKOverlay`**를 붙이는 실전 가이드입니다.
> Public 레포 보안 원칙에 따라 **실제 Supabase URL·키·프로젝트 ID는 절대 코드에 직접 적지 않고**, git-ignored `.xcconfig` / `Info.plist`로 주입합니다.

---

## 0. 사전 준비: Supabase 카탈로그 접속 정보 주입 (앱 정보 가져오기)

`PromoCatalogClient`는 내부적으로 Supabase REST API(`GET /rest/v1/app_promo?is_active=eq.true&order=priority.asc`)를 호출해 **Live 상태인 앱 목록만** 가져옵니다.

1. **Git에 올라가지 않는 `Secrets.xcconfig`**에 아래 두 값을 추가합니다. (`xcconfig`에서는 `//`가 주석으로 처리되므로 `https:/$()/` 형태를 권장합니다.)

```text
PROMO_SUPABASE_URL = https:/$()/YOUR_PROJECT_REF.supabase.co
PROMO_SUPABASE_ANON_KEY = YOUR_SUPABASE_ANON_KEY
```

2. 타깃 `Info.plist`에 매핑합니다.

```xml
<key>PROMO_SUPABASE_URL</key>
<string>$(PROMO_SUPABASE_URL)</string>
<key>PROMO_SUPABASE_ANON_KEY</key>
<string>$(PROMO_SUPABASE_ANON_KEY)</string>
```

> **보안 주의:** 클라이언트에는 반드시 읽기 전용 **`anon` 키**만 사용하세요. `service_role` 키는 절대 앱 바이너리나 저장소에 포함하지 마세요.

---

## 1. 공용 `AppPromoManager` 생성

앱 전역에서 카탈로그 클라이언트(`PromoCatalogClient`)와 쿨다운 가드(`PromoFrequencyGuard`)를 공유할 파일(`AppPromoManager.swift`)을 하나 만듭니다.

```swift
import Foundation
import XDragonsAppPromo

enum AppPromoManager {
    static let client: PromoCatalogClient = {
        guard
            let urlString = Bundle.main.object(forInfoDictionaryKey: "PROMO_SUPABASE_URL") as? String,
            let url = URL(string: urlString),
            let anonKey = Bundle.main.object(forInfoDictionaryKey: "PROMO_SUPABASE_ANON_KEY") as? String,
            !anonKey.isEmpty
        else {
            fatalError("Missing PROMO_SUPABASE_URL or PROMO_SUPABASE_ANON_KEY in Info.plist")
        }

        return PromoCatalogClient(
            supabaseURL: url,
            anonKey: anonKey
        )
    }()

    /// 글로벌 48시간 / 동일 앱 7일 / 세션당 1회 제한 기본 적용
    static let frequencyGuard = PromoFrequencyGuard()
}
```

### `PromoCatalogClient`가 자동으로 처리해 주는 것들
* `Bundle.main.bundleIdentifier`와 동일한 **자기 자신(`bundle_id`) 자동 제외**
* `isPro == true`일 때 **즉시 빈 배열 반환** (네트워크 호출 안 함)
* 기기 로케일(`en`, `ko`, `es-MX` 등) 우선 정렬 및 `translations` 폴백 (`exact -> language -> en -> first`)
* 오프라인/네트워크 오류 시 `UserDefaults` 캐시 자동 폴백

---

## 2. 노출 위치 ①: Settings / Profile 화면 (`Log Out` 버튼 바로 위)

`ProfilePromoSectionView`는 유료(`isPro == true`)이거나 노출할 앱이 없으면 자동으로 아무것도 그리지 않습니다.
**권장 위치:** Profile / Settings 화면의 **`Log Out` 버튼 바로 위** (`Log Out` 버튼이 없는 앱은 최하단 앱 버전 텍스트 바로 위)

### A. `ScrollView` / `VStack` 기반 설정 화면

```swift
import SwiftUI
import XDragonsAppPromo

struct SettingsView: View {
    // StoreKit 2 또는 RevenueCat에서 관리하는 로컬 Pro 상태 연결
    @EnvironmentObject private var subscriptionManager: SubscriptionManager

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // ... 기존 설정 항목들 ...

                if !subscriptionManager.isPro {
                    ProfilePromoSectionView(
                        isPro: subscriptionManager.isPro,
                        client: AppPromoManager.client,
                        title: String(localized: "Built by an Indie Dev"),
                        subtitle: String(localized: "Thanks for using this app! Here are a few other handy tools I made.")
                    )
                }

                Button("Log Out", role: .destructive) {
                    // 로그아웃 처리
                }

                Text("v1.0.0")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}
```

### B. `Form` / `List` 기반 설정 화면 (`List` 지연 렌더링 주의 — 권장 패턴)

> **주의:** `ProfilePromoSectionView`는 초기 상태(`apps.isEmpty`)에서 빈 `Group`을 반환합니다. `List` / `Form`의 `Section` 안에 바로 넣으면 SwiftUI의 지연 레이아웃 특성상 행(row)이 생성되지 않아 내부 `.task(id: isPro)`가 **실행되지 않고 앱 목록이 비어 보이는 현상**이 발생할 수 있습니다.
> 따라서 `List` / `Form` 기반 설정 화면에서는 아래처럼 **`List`/`Form` 자체에 `.task(id: isPro)`를 붙여** `promoApps`를 직접 로드한 뒤, 네이티브 `Section`으로 렌더링하는 것을 권장합니다.

```swift
@State private var promoApps: [PromoApp] = []

var body: some View {
    List {
        // ... 기존 Section들 ...

        if !subscriptionManager.isPro && !promoApps.isEmpty {
            Section {
                ForEach(promoApps) { app in
                    let localized = app.localizedContent(for: .current)
                    Button {
                        openPromoApp(app)
                    } label: {
                        HStack(spacing: 12) {
                            // 44x44 AsyncImage(url: URL(string: app.iconUrl ?? ""))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(localized?.name ?? app.appId)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                if let tagline = localized?.tagline, !tagline.isEmpty {
                                    Text(tagline)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Built by an Indie Dev")
            } footer: {
                Text("Thanks for using this app! Here are a few other handy tools I made.")
            }
        }

        Section {
            Button("Log Out", role: .destructive) {
                // 로그아웃 처리
            }
        }
    }
    .task(id: subscriptionManager.isPro) {
        guard !subscriptionManager.isPro else {
            promoApps = []
            return
        }
        promoApps = await AppPromoManager.client.eligibleApps(
            isPro: subscriptionManager.isPro,
            locale: .current
        )
    }
}

private func openPromoApp(_ app: PromoApp) {
    let fallbackURL = URL(string: app.appStoreUrl)
    // rootVC를 찾아 SKStoreProductViewController(또는 URL 폴백) 표시
    // AppStorePromoPresenter.shared.presentStoreSheet(appStoreId: app.appleStoreId, fallbackURL: fallbackURL, from: rootVC)
    if let fallbackURL {
        AppStorePromoPresenter.shared.openAppStoreURL(fallbackURL)
    }
}
```

### 다국어 타이틀 권장 문구 (`Localizable.xcstrings` / `.strings`)
* **en:** `Built by an Indie Dev` / `Thanks for using this app! Here are a few other handy tools I made.`
* **ko:** `인디 개발자가 만든 다른 앱` / `앱을 사용해 주셔서 감사해요! 직접 만든 유용한 다른 앱들도 구경해 보세요.`
* **es-MX:** `Creado por un dev indie` / `¡Gracias por usar esta app! Aquí tienes otras herramientas útiles que creé.`

---

## 3. 노출 위치 ②: 핵심 작업 완료 후 (`SKOverlay` 배너)

무료 사용자가 앱의 핵심 작업을 완료한 직후 하단에 `SKOverlay` 추천 배너를 띄웁니다.

* **트리거 추천 시점 예시:**
  * **TipLog / 기록형 앱:** 새 팁·근무·증상·지출 기록 저장 완료 직후
  * **계산기 앱:** 계산 결과 저장 또는 공유 완료 직후
* **쿨다운:** 한 번 노출되면 같은 세션 재노출 차단 + **48시간 글로벌 쿨다운** + **동일 앱 7일 쿨다운**이 자동 적용됩니다.

```swift
import SwiftUI
import XDragonsAppPromo

struct AddEntryView: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @State private var promoTrigger = 0

    var body: some View {
        VStack {
            // ... 입력 폼 ...

            Button("Save") {
                saveEntry()
                // 저장 성공 직후 트리거 증가 (isPro면 내부에서 자동 무시됨)
                promoTrigger += 1
            }
        }
        .postActionAppPromo(
            trigger: promoTrigger,
            isPro: subscriptionManager.isPro,
            client: AppPromoManager.client,
            frequencyGuard: AppPromoManager.frequencyGuard,
            style: .sheet(
                title: String(localized: "Entry saved!"),
                subtitle: String(localized: "Enjoying the app? Here's another small tool I built."),
                ctaTitle: String(localized: "Check it out"),
                dismissTitle: String(localized: "Maybe later")
            )
        )
    }

    private func saveEntry() {
        // 저장 로직
    }
}
```

> **주의:** 화면을 저장 직후 바로 `dismiss()` 해버리는 Sheet/Modal이라면, **부모 화면(메인 TabView 또는 목록 화면)**에 `.postActionAppPromo(...)`를 달아두고 `onSaved` 콜백에서는 플래그만 켠 뒤 `.sheet(isPresented:onDismiss:)` 내부에서 `promoTrigger += 1`을 올려야 시트 닫힘 애니메이션과 충돌 없이 프로모션 시트/`SKOverlay`가 안정적으로 표시됩니다.

---

## 4. 스토어 메타데이터 & `fastlane/metadata/` 정리 (심사 리젝 방지)

크로스 앱 프로모션(`ProfilePromoSectionView`, `SKOverlay`)은 무료 사용자에게 자사 다른 앱을 노출하므로, 스토어 설명에 **"광고 없음"** 계열 문구가 남아 있으면 App Store / Google Play 심사에서 허위·과장 문구로 리젝될 수 있습니다.

* **제거 대상 문구 예시:**
  * 영어: `No Ads`, `Zero Ads`, `Ad-Free`, `100% Ad Free`, `Without Ads`
  * 한국어: `광고 없음`, `광고 제로`, `무광고`
  * 스페인어 등 다국어: `Sin anuncios`, `Cero anuncios`, `Sin publicidad` 등
* **확인 및 수정 위치:**
  * `fastlane/metadata/` 하위 모든 로케일의 **`promotional_text.txt`**, **`description.txt`**, `subtitle.txt` (Android: `short_description.txt`, `full_description.txt`)
  * 앱 내 온보딩·페이월(`Paywall`) 문구 중 무료 버전에도 광고가 전혀 없다고 표현한 문구
* **적용 방법:** 해당 문구를 자연스럽게 제거·수정한 뒤 **반드시 `fastlane/metadata/` 파일에 직접 반영**해 배포 파이프라인과 동기화하세요.

---

## 5. 앱별 연동 검증 체크리스트

- [ ] **무료 유저 확인:** `isPro == false`일 때 Profile/Settings의 `Log Out` 버튼 위(또는 최하단)에 자기 자신을 제외한 Live 앱 카드들이 아이콘과 함께 표시되는가?
- [ ] **유료 유저 숨김:** `isPro == true`로 전환 시 Settings 섹션과 작업 완료 `SKOverlay`가 즉시 사라지는가?
- [ ] **자기 자신 제외:** 현재 앱(`Bundle.main.bundleIdentifier`)이 목록에 중복 노출되지 않는가?
- [ ] **다국어 확인:** 기기 언어를 `en` / `ko` / `es-MX`로 바꿨을 때 앱 태그라인이 해당 언어로 표시되는가?
- [ ] **스토어 메타데이터 정리:** `fastlane/metadata/`의 `promotional_text.txt`, `description.txt` 등에서 `no ads`, `zero ads`, `ad-free`, `광고 없음` 등의 문구를 제거하고 반영했는가?
- [ ] **실기기 StoreKit 확인:**
  * 시뮬레이터: 카드 탭 시 App Store URL 폴백으로 동작 (`SKOverlay`는 시뮬레이터 미지원)
  * 실기기(TestFlight / App Store): 카드 탭 시 `SKStoreProductViewController` 시트, 작업 완료 후 하단 `SKOverlay` 배너 노출

---

## 6. 다른 앱에서 바로 쓰는 AI 에이전트 요청 프롬프트

다른 SwiftUI 앱 프로젝트를 열고 아래 문장을 그대로 전달하면 됩니다:

> `XDragonsAppPromo`의 `INTEGRATION_GUIDE.md`를 참고해서 이 앱에 cross-app promo를 연동해줘.
> 1. `Secrets.xcconfig`와 `Info.plist`에 `PROMO_SUPABASE_URL`, `PROMO_SUPABASE_ANON_KEY` 키를 연결하고 `AppPromoManager`를 만들어줘(실제 키는 하드코딩하지 마).
> 2. Settings/Profile 화면의 `Log Out` 버튼 바로 위(`Log Out` 버튼이 없으면 최하단 앱 버전 위)에 프로모션 앱 목록(타이틀 + 친근한 인디 개발자 서브타이틀)을 추가하고, 유료(`isPro`) 유저에게는 숨겨줘. (`ScrollView`에서는 `ProfilePromoSectionView`를 사용하고, `List`/`Form` 기반 화면에서는 지연 렌더링으로 `.task`가 안 탈 수 있으니 `List`/`Form` 자체에 `.task(id: isPro)`를 붙여 `eligibleApps`를 로드한 뒤 네이티브 `Section`으로 렌더링해 줘.)
> 3. 핵심 기록 저장이 완료되는 메인 화면에 `.postActionAppPromo(...)`를 연결해줘.
> 4. `fastlane/metadata/`의 모든 로케일 파일(`promotional_text.txt`, `description.txt` 등)에서 `no ads`, `zero ads`, `ad-free`, `광고 없음` 같은 문구가 있으면 제거하고 반영해줘.
