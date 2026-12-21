# XDragonsAppPromo

Cross-app promotion module shared across FiveDragon Swift/SwiftUI apps and Flutter (via CocoaPods + `MethodChannel`).

## Features

- Zero-dependency `URLSession` client for Supabase `public.app_promo` with `UserDefaults` cache fallback.
- Automatic self-exclusion (`bundle_id != currentBundleId`), `isPro` hiding, locale fallback (`exact -> language -> en -> first`), and region filtering.
- `PromoFrequencyGuard` enforcing global cooldown (48h default), per-app cooldown (7d default), and max 1 `SKOverlay` per session.
- `AppStorePromoPresenter` for `SKOverlay` and `SKStoreProductViewController` (with App Store URL fallback).
- SwiftUI `ProfilePromoSectionView` and `.postActionAppPromo(...)` modifier.

## Swift Package Manager (Swift Apps)

Add as a local package or Git URL in Xcode (`File -> Add Package Dependencies...`):

```swift
import XDragonsAppPromo
```

## CocoaPods (Flutter / Podfile)

```ruby
pod 'XDragonsAppPromo', :path => '../../../XDragonsAppPromo'
```
