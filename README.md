# XDragonsAppPromo

Zero-dependency Swift module for cross-app promotion across Swift/SwiftUI apps and Flutter (via CocoaPods + `MethodChannel`).

> **SwiftUI 앱(TipLog 등) 상세 연동 가이드:** [INTEGRATION_GUIDE.md](./INTEGRATION_GUIDE.md) (카탈로그 Fetch 설정, Settings/Profile 노출 위치, 작업 완료 후 `SKOverlay` 트리거 및 검증 체크리스트)

## Features

- **Zero external dependencies**: Pure `URLSession` client for Supabase REST (`public.app_promo`) with `UserDefaults` offline cache fallback.
- **Smart filtering**:
  - Automatic self-exclusion (`bundle_id != currentBundleId`).
  - Immediate hide when `isPro == true`.
  - Locale fallback (`exact -> language -> en -> first`) and ISO region filtering.
- **Frequency & cooldown guard (`PromoFrequencyGuard`)**:
  - Global cooldown (48h default), per-app cooldown (7d default), and max 1 `SKOverlay` per session.
- **StoreKit presentation (`AppStorePromoPresenter`)**:
  - `SKOverlay` for non-intrusive post-action banners.
  - `SKStoreProductViewController` with App Store URL fallback for Profile/Settings cards.

---

## Security Guidelines

- **Never commit real credentials**: Store your Supabase URL and `anon` key in a git-ignored `.xcconfig` / `Secrets.plist` or inject via CI/CD environment variables.
- **Read-only `anon` key only**: Client apps must only use the public `anon` key paired with Row Level Security (`SELECT` only where `is_active = true`). Never ship a `service_role` key in any client binary or repo.
- **Local entitlement checks**: Determine `isPro` locally in each app via StoreKit 2 or RevenueCat. Do not store other apps' user/subscription data in the shared promo catalog table.

---

## Installation

### Swift Package Manager (Swift / SwiftUI Apps)

In Xcode: **File → Add Package Dependencies...**

```text
https://github.com/esc16/XDragonsAppPromo.git
```

Select **Up to Next Major Version** from `0.2.0`, then:

```swift
import XDragonsAppPromo
```

### CocoaPods (Flutter / UIKit Apps)

In `ios/Podfile`:

```ruby
pod 'XDragonsAppPromo', :git => 'https://github.com/esc16/XDragonsAppPromo.git', :tag => '0.2.0'
```

---

## SwiftUI Integration Guide

### 1. Create a Shared Promo Manager

Load `PROMO_SUPABASE_URL` and `PROMO_SUPABASE_ANON_KEY` from your app's `Info.plist` (backed by a git-ignored `.xcconfig`):

```swift
import Foundation
import XDragonsAppPromo

enum AppPromoConfig {
    static let client: PromoCatalogClient = {
        let urlString = (Bundle.main.object(forInfoDictionaryKey: "PROMO_SUPABASE_URL") as? String)
            ?? "https://YOUR_PROJECT_REF.supabase.co"
        let anonKey = (Bundle.main.object(forInfoDictionaryKey: "PROMO_SUPABASE_ANON_KEY") as? String)
            ?? "YOUR_SUPABASE_ANON_KEY"

        return PromoCatalogClient(
            supabaseURL: URL(string: urlString)!,
            anonKey: anonKey
        )
    }()

    static let frequencyGuard = PromoFrequencyGuard()
}
```

### 2. Add `ProfilePromoSectionView` to Profile / Settings

Place it near the bottom of your Settings/Profile `List` or `ScrollView`. It automatically hides when `isPro == true` or when no eligible apps are available:

```swift
import SwiftUI
import XDragonsAppPromo

struct SettingsView: View {
    @AppStorage("isPro") private var isPro = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // ... your settings sections ...

                ProfilePromoSectionView(
                    isPro: isPro,
                    client: AppPromoConfig.client,
                    title: NSLocalizedString("Built by an Indie Dev", comment: ""),
                    subtitle: NSLocalizedString("Thanks for using this app! Here are a few other handy tools I made.", comment: "")
                )
            }
            .padding()
        }
    }
}
```

### 3. Trigger `SKOverlay` After a Core Action

Increment a `promoTrigger` integer after a free user finishes a key action (e.g., saving an entry). If `isPro == true` or cooldowns have not elapsed, nothing is shown:

```swift
import SwiftUI
import XDragonsAppPromo

struct MainActionView: View {
    @AppStorage("isPro") private var isPro = false
    @State private var promoTrigger = 0

    var body: some View {
        VStack {
            Button("Save Entry") {
                saveEntry()
                promoTrigger += 1
            }
        }
        .postActionAppPromo(
            trigger: promoTrigger,
            isPro: isPro,
            client: AppPromoConfig.client,
            frequencyGuard: AppPromoConfig.frequencyGuard,
            style: .sheet(
                title: NSLocalizedString("Entry saved!", comment: ""),
                subtitle: NSLocalizedString("Enjoying the app? Here's another small tool I built.", comment: ""),
                ctaTitle: NSLocalizedString("Check it out", comment: ""),
                dismissTitle: NSLocalizedString("Maybe later", comment: "")
            )
        )
    }

    private func saveEntry() {
        // Save logic
    }
}
```

---

## UIKit / Flutter `MethodChannel` Usage

For UIKit or Flutter apps, call `AppStorePromoPresenter.shared` directly on `@MainActor`:

```swift
import UIKit
import XDragonsAppPromo

// Show SKOverlay banner
AppStorePromoPresenter.shared.presentOverlay(appStoreId: "1234567890", in: windowScene)

// Dismiss SKOverlay banner
AppStorePromoPresenter.shared.dismissOverlay(in: windowScene)

// Present in-app App Store sheet (with URL fallback)
AppStorePromoPresenter.shared.presentStoreSheet(
    appStoreId: "1234567890",
    fallbackURL: URL(string: "https://apps.apple.com/app/id1234567890"),
    from: topViewController
)
```

---

## Supabase Schema & RLS Reference

```sql
create table if not exists public.app_promo (
  app_id text primary key,
  bundle_id text not null unique,
  apple_store_id text not null,
  app_store_url text not null,
  play_store_url text,
  icon_url text,
  priority int not null default 100,
  is_active boolean not null default true,
  supported_locales text[] not null default '{}',
  regions text[] not null default '{}',
  translations jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.app_promo enable row level security;

drop policy if exists "app_promo_public_read" on public.app_promo;
create policy "app_promo_public_read"
  on public.app_promo
  for select
  to anon, authenticated
  using (is_active = true);
```
