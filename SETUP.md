# Batalyze — Setup & Build Guide

Batalyze is a SwiftUI iOS app for baseball/softball swing analysis (camera capture,
on-device ML for bat/pose detection, swing metrics, Supabase auth, RevenueCat
subscriptions, and an OpenAI "Coach B"). This guide gets the project building and
launching.

> **You need a Mac with Xcode 15 or newer.** iOS apps can only be built on macOS.

## 1. Generate the Xcode project

The `.xcodeproj` is generated from `project.yml` (via [XcodeGen](https://github.com/yonaskolb/XcodeGen))
and is **not** checked into git.

```bash
brew install xcodegen     # one time
cd batalyze
xcodegen generate         # creates Batalyze.xcodeproj
open Batalyze.xcodeproj
```

On first open, Xcode resolves the Swift Package dependencies (Supabase, RevenueCat)
automatically. Select an iOS 16+ simulator or a device and press ⌘R.

## 2. What runs out of the box

With placeholder config (a fresh checkout), the app **launches to the login screen**.
It will not crash on missing keys — the services degrade gracefully:

- **Supabase** runs in "offline mode" until you add real credentials; auth simply fails.
- **RevenueCat** is skipped until a real key is present; the paywall shows an
  "unavailable" message instead of crashing.
- **OpenAI coaching** returns a friendly "not configured" error until a key is added.

The **camera/AR preview** requires a **physical device** — ARKit world tracking does
not run in the iOS Simulator (you'll see a black AR view in the simulator, which is expected).

## 3. Add your credentials

Edit the placeholder plists in `Batalyze/Resources/` (or copy them to `*.local.plist`,
which git ignores, and point the bundle at those):

| File | Keys |
|------|------|
| `SupabaseConfig.plist`    | `SUPABASE_URL`, `SUPABASE_ANON_KEY` |
| `RevenueCatConfig.plist`  | `REVENUECAT_API_KEY` (public SDK key) |
| `OpenAIConfig.plist`      | `OPENAI_API_KEY` |

> ⚠️ **Security:** shipping an OpenAI key inside an app binary is insecure — anyone can
> extract it. Before release, move the OpenAI call behind a backend proxy (e.g. a
> Supabase Edge Function). The current in-app key is fine for local development only.

You'll also need to provision the backends:

- **Supabase:** create a `user_profiles` table (`id uuid` PK matching `auth.users.id`,
  `email text`, `full_name text`, `is_subscribed bool`, `active_entitlements text[]`,
  `created_at`, `updated_at`) plus row-level security policies. Enable the Apple/Google
  providers you intend to use.
- **RevenueCat:** create products/offerings and an entitlement named `pro_access`
  (the ID the app checks).

## 4. What is intentionally deferred (Tier B)

This pass got the project **building and launching** (Tier A). The following are
scaffolded but **not yet functional**, by design:

- **On-device ML (bat + pose detection).** The TensorFlow Lite path is gated behind
  `#if canImport(TensorFlowLiteSwift)` and is **compiled out** because (a) the two
  `.tflite` model files in `Resources/` are empty placeholders and (b) TFLite has no
  clean Swift Package. To enable: add a TensorFlow Lite dependency (CocoaPods
  `TensorFlowLiteSwift` is the common route), drop in real models, and the gated code
  compiles back in.
- **Apple / Google Sign-In.** Only the Supabase token exchange is wired; the buttons
  pass placeholder tokens and are rejected with a clear message. Real sign-in needs
  `AuthenticationServices` (Apple) and the `GoogleSignIn` SDK to produce ID tokens.
- **Swing-metric accuracy.** Bat-speed calibration, 240fps capture, and the AR
  bat-path are placeholders and not yet physically accurate.

## 5. Notable fixes applied in this pass

- Added the missing Xcode project (`project.yml`), `Info.plist` (with camera/mic
  usage strings), asset catalog, and `.gitignore`.
- Fixed compile errors: duplicate variable declarations in `CameraViewModel`, an
  undefined `viewModel` reference and illegal struct mutation in `CameraView`, a
  property-name typo in `PurchaseService`.
- Renamed the RevenueCat import from the legacy `Purchases` module to `RevenueCat`,
  and ensured the SDK is actually configured at launch (guarded by `Purchases.isConfigured`).
- Rewrote Supabase auth to the supabase-swift 2.x async API (`authStateChanges` stream,
  `signInWithIdToken(credentials:)`).
- Replaced the `OpenAIKit` dependency with a small `URLSession`-based OpenAI client.
- Made Supabase/OpenAI/RevenueCat config-missing states non-fatal so the app launches.
