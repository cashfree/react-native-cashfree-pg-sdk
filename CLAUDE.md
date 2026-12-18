# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

This is the **react-native-cashfree-pg-sdk** — a React Native SDK that bridges JavaScript and native payment processing (iOS/Android) for Cashfree Payment Gateway. It is distributed as an NPM package with native modules on both platforms.

Current version: **3.1.1** (iOS native: 2.5.3 under CocoaPods, 2.6.0 under SPM; Android native: 2.8.1)

**Requires React Native 0.73.0 or newer.** As of 3.0.0 the SDK is a codegen TurboModule on
both platforms and no longer depends on React Native's legacy-module interop layer; it still
works unmodified on the legacy architecture. See [docs/MIGRATION-3.0.md](docs/MIGRATION-3.0.md)
for the merchant-facing migration notes (the only breaking change is the RN floor).

3.x is published under the npm dist-tag **`turbo`** (3.0.0 released 2026-10-13); `latest` is
the 2.x line from `master`. Merchants install it with
`npm install react-native-cashfree-pg-sdk@turbo cashfree-pg-api-contract@2.2.0` then
`cd ios && pod install` (`pod update CashfreePG` when upgrading from a release with an older
`CashfreePG` pin). Keep README.md, docs/MIGRATION-3.0.md and this paragraph in step when the
install command, contract pin or native SDK versions change.

## Commands

### SDK (root)

```sh
yarn                  # Install dependencies
yarn bootstrap        # Full setup: install deps + all three sample app deps
yarn prepare          # Compile with react-native-builder-bob (outputs to lib/); also runs before publish
yarn lint             # ESLint on all JS/TS/TSX files
yarn typescript       # Type-check without emitting (tsc --noEmit)
yarn test             # Run Jest tests
yarn release          # Cut a release with release-it
```

### Sample Apps

> **Important:** The sample apps use **npm** (each has `package-lock.json`). Always use `npm`, never `yarn`, for sample app commands — Yarn Berry treats them as separate projects and fails.

```sh
yarn pods:oldarch              # Install iOS CocoaPods for a sample app (also pods:newarch, pods:expo)
npm --prefix sampleApps/OldArchSample run android   # old-arch control (RN 0.73)
npm --prefix sampleApps/NewArchSample run android   # new-arch repro (RN 0.81, bridgeless)
npm --prefix sampleApps/ExpoSample run prebuild   # Expo needs prebuild first
npm --prefix sampleApps/ExpoSample run android    # merchant's exact stack
```

### Single test file

```sh
yarn test -- path/to/test.spec.ts
```

## Architecture

### Layer structure

```
JS/TS Layer (src/)
    ↓  codegen Spec (src/NativeCashfreePgApi.ts) via TurboModuleRegistry
Generated glue (RNCashfreePgApiSpec, codegen'd from the Spec at build time)
    ↓
iOS: CashfreePgApiAdapter.{h,mm}   Android: NativeCashfreePgApiSpec (generated base class)
    ↓  owns ObjC class `CashfreePgApi`      ↓  extended by CashfreePgApiModule
Platform SDKs (CashfreePG CocoaPod / Cashfree PG Gradle dependency)
```

The SDK is a TurboModule on both platforms, described by a single codegen spec. `codegenConfig`
in `package.json` (name `RNCashfreePgApiSpec`) drives React Native's codegen to generate the
native-side interfaces (`NativeCashfreePgApiSpec.h` on iOS, `NativeCashfreePgApiSpec` base class
on Android) from that one spec — one signature per method, shared by both platforms. This is why
`getInstalledUpiApps()` became a single `Promise<string>` natively: codegen can't express "Android
answers via callback, iOS via event" as two different contracts. The JS-visible result is unchanged
(both platforms already answered `"[]"` for an empty list).

The module still works with the interop layer off and, unmodified, on the legacy architecture —
`NativeModules.CashfreePgApi` resolves to the same TurboModule either way.

### Source (`src/`)

- [src/NativeCashfreePgApi.ts](src/NativeCashfreePgApi.ts) — The codegen spec (`Spec extends TurboModule`). Every native method surfaced by the SDK is declared here; this is the single source of truth codegen reads to generate both platforms' native interfaces. Not shipping this file in the npm tarball would mean codegen produces nothing for consumers — verify its presence with `npm pack`.
- [src/index.ts](src/index.ts) — Main entry. Contains `CFPaymentGateway` class which resolves the `CashfreePgApi` TurboModule via `TurboModuleRegistry`/`NativeCashfreePgApi` and wires up a `NativeEventEmitter` for success/failure/event callbacks. Exports `CFPaymentGatewayService` singleton and all public types. Key methods: `doPayment`, `doWebPayment`, `doUPIPayment`, `doCardPayment`, `doSubscriptionPayment`, `makePayment` (element routing), `makeSubsPayment` (subscription element routing), `doPPIWalletPayment` (PPI wallet, pure JS, returns a Promise — not in the codegen spec).
- [src/Card/CFCardComponent.tsx](src/Card/CFCardComponent.tsx) — `CFCard` React component for card element payments. Handles Luhn validation, card network detection (Visa, MC, Amex, RuPay, etc.), BIN-based TDR fetching, and exposes an imperative handle (`doPayment`, `doPaymentWithPaymentSessionId`) via `forwardRef`. Makes live HTTP calls to `https://api.cashfree.com/pg/sdk/js/{sessionId}/cardBin` and `.../v2/tdr` during card input (uses `sandbox.cashfree.com` for `SANDBOX` environment).
- [src/Card/CFSubsCardComponent.tsx](src/Card/CFSubsCardComponent.tsx) — `CFSubsCard` React component for NonPCI subscription card input. Handles card number formatting (4-digit groups), Luhn validation, BIN lookup via `POST /pg/sdk/js/subscription/card/bin` (authenticated with `x-sub-session-id`), and exposes an imperative handle (`doSubscriptionPayment`, `doSubscriptionPaymentWithNewSession`) via `forwardRef`. Exported as `CFSubsCard` from `src/index.ts`. Accepts `cfSubscriptionSession` (required) and `cardListener` (required callback receiving a JSON string with `card_network`, `card_bin_info`, `input_validation`, `luhn_check_info`, `last_four_digit`, `card_length`).
- [src/Card/index.ts](src/Card/index.ts) — Re-exports `CFCard` (default) from `CFCardComponent` and `SubsCardInput` (named) from `CFSubsCardComponent`.
- [src/CFErrorResponse.ts](src/CFErrorResponse.ts) — `CFErrorResponse`, the single error type for all flows (native `cfFailure` via `fromJSON`, and PPI wallet rejections via its optional `{ message, code, type }` constructor). Re-exported from `src/index.ts`.
- [src/PPIWallet/PPIWalletPayment.ts](src/PPIWallet/PPIWalletPayment.ts) — `doPPIWalletPayment(payment: CFPPIWalletPayment): Promise<unknown>`, exposed as `CFPaymentGatewayService.doPPIWalletPayment`. Pure JS (no native code): POSTs `{ payment_session_id, payment_method: { app } }` (camelCase `CFPPIWallet` fields mapped explicitly to the API's `wallet_id` / `user_id` / `cf_sub_wallet_id`) to `/pg/orders/sessions` on `sandbox.cashfree.com` / `api.cashfree.com` by `session.environment` (any other value is rejected, never defaulted to prod). Resolves with the API JSON as-is; rejects with the SDK's shared `CFErrorResponse` (`getType()` = `validation_error` (nothing sent) | `network_error` (no response) | the API's own error type, or `api_error` + `request_failed` + a generic message when the body is missing/not JSON — including a non-JSON 2xx). Re-runs `new CFPPIWallet(...)` so mutated or hand-built objects are re-validated and stray keys dropped. Request carries PII (phone, user_id) — never log it.

### Native modules

**iOS** ([ios/](ios/)):
- [CashfreePgApiAdapter.h](ios/CashfreePgApiAdapter.h) / [CashfreePgApiAdapter.mm](ios/CashfreePgApiAdapter.mm) — The ObjC TurboModule adapter. It declares and implements the ObjC class **`CashfreePgApi`** (deliberately not renamed to match the file — React Native's TurboModule lookup resolves `NSClassFromString("CashfreePgApi")` directly, before consulting `RCTGetModuleClasses()`, so the class name is load-bearing and must stay `CashfreePgApi` regardless of the file's name). Under `RCT_NEW_ARCH_ENABLED` it conforms to the codegen'd `NativeCashfreePgApiSpec` protocol; otherwise to plain `RCTBridgeModule`. It is an `RCTEventEmitter` subclass — the single module that now emits every event (`cfSuccess`, `cfFailure`, `cfEvent`, `cfUpiApps`) via `supportedEvents`. Each exported method (`doPayment`, `doUPIPayment`, `doWebPayment`, `doSubscriptionPayment`, `doCardPayment`, `doElementUPIPayment`, `doElementNBPayment`, `doSubsCardPayment`, `doSubsUPIPayment`, `doSubsNBPayment`, `getInstalledUpiApps` (Promise-based), `setCallback`, `setEventSubscriber`, `removeEventSubscriber`) is a thin `RCT_EXPORT_METHOD` forwarding to `_impl`, an instance of `CashfreePgApiImpl`.
- [ios/Swift/CashfreePgApi.swift](ios/Swift/CashfreePgApi.swift) — The Swift implementation, exposed to ObjC as **`CashfreePgApiImpl`** (not `CashfreePgApi` — that ObjC name belongs to the adapter above; keeping the Swift class under a different bridged name avoids both compiling to `CashfreePgApi.o` and colliding at link time). Implements the actual payment logic via `CFPaymentGatewayService`, plus `getInstalledUpiApps` (resolves a JSON string; `"[]"` when no UPI app is installed). Callback is registered via `setCallback()` which calls `CFPaymentGatewayService.getInstance().setCallback(self)`. Implements `CFResponseDelegate` with `verifyPayment(order_id:)`, `onError(_:order_id:)`, and `receivedEvent(event_name:meta_data:)`, which hand off to `CashfreeEmitter` to emit back to JS.
- `ios/Swift/CashfreeEmitter.swift` — Singleton event dispatcher. Holds a reference to the registered `RCTEventEmitter` (now the adapter's `CashfreePgApi` instance itself, registered via `registerEventEmitterWithEventEmitter:` in the adapter's `init`) and calls `sendEvent`. The `allEvents` array here must match JS listener names.
- CocoaPod: `CashfreePG 2.5.3` (declared in `react-native-cashfree-pg-sdk.podspec`; exact version pin, not pessimistic). 2.5.3 is the last version on CocoaPods trunk, which is read-only.
- **Swift Package Manager** (RN 0.89+ default; CocoaPods stays supported) — see [Package.swift](Package.swift):
  - Layout: Swift sources live only in `ios/Swift/` (SwiftPM cannot mix Swift and Objective-C in one target). `ios/` holds the Objective-C(++) target. `package.json` carries `swiftpmConfig.name` (`ReactNativeCashfreePgSdk`), which RN's autolinker uses to find the library product, and ships `Package.swift` in `files`.
  - **`CashfreePgApiImplBridge.{h,m}`** is a plain-Objective-C wrapper over the Swift `CashfreePgApiImpl`/`CashfreeEmitter`. It is the only file that imports the Swift module, because `@import` is rejected in Objective-C++ (`CashfreePgApiAdapter.mm`). The `.mm` adapter only sees the bridge. Every `RCT_EXPORT_METHOD` in the adapter needs a matching `- (void)<name>` in the bridge header; a jest test enforces it.
  - **`CASHFREE_SWIFTPM`** (defined by `Package.swift` for the Swift and Objective-C targets) switches the Swift import in the bridge (`@import ReactNativeCashfreePgSdkSwift;` vs the generated `react_native_cashfree_pg_sdk-Swift.h`) and `CashfreeNativeVersion.value` (`2.6.0` under SPM, `2.5.3` under CocoaPods).
  - The manifest links all five `core-ios-sdk` products (`CashfreePG`, `CashfreePGUISDK`, `CashfreePGCoreSDK`, `CashfreeAnalyticsSDK`, `CFNetworkSDK`) at `exact: "2.6.0"`, plus Foundation, UIKit and `WebKit` (mirrors the podspec's `s.frameworks = "WebKit"`; the checkout UI uses `WKWebView`).
  - RN resolves the manifest through a symlink under `<app>/ios/build/generated/autolinking/libs/`, so the relative paths to RN's xcframeworks and codegen output are fixed; do not "tidy" them. `DEBUG`/`NDEBUG` must follow the build configuration to match the prebuilt React framework.
- Deleted in the TurboModule migration (do not resurrect): `CashfreePgApi.m` (ObjC bridge, superseded by the adapter), `CashfreeEventEmitter.swift`/`.m` (separate `RCTEventEmitter` subclass — the adapter is now the sole emitter).

**Android** ([android/](android/)):
- [CashfreePgApiModule.java](android/src/main/java/com/reactnativecashfreepgsdk/CashfreePgApiModule.java) — `extends NativeCashfreePgApiSpec`, the abstract base class codegen generates from `src/NativeCashfreePgApi.ts`. Implements `CFCheckoutResponseCallback`, `CFEventsSubscriber`, `CFSubscriptionResponseCallback`. Parses JSON payment data from JS, calls Cashfree Android SDK, emits events via `RCTDeviceEventEmitter` (moved from `NativeAppEventEmitter` — see migration notes if you were listening directly instead of via `setCallback`). Subscription element methods: `doSubsCardPayment`, `doSubsUPIPayment`, `doSubsNBPayment` (routed by `doSubscriptionElementPayment`). `getInstalledUpiApps` resolves its Promise with a JSON string (`"[]"` on an empty list).
  - **Callback re-registration is load-bearing.** Every payment method calls `registerCheckoutCallback()` (or `registerSubscriptionCallback()`) before starting, so the current module instance always receives the result — including after Android recreates the host Activity when a UPI app returns. It sets a single callback rather than appending, so it never duplicates. Do not "simplify" it down to the one call in `setCallback()`. iOS needs no equivalent.
- `CashfreePgApiPackage.java` — `extends TurboReactPackage`, registers the module with React Native for both architectures.
- Gradle dependency: `com.cashfree.pg:api:2.8.1`.

### Build output (`lib/`)

Built by **react-native-builder-bob** into three targets:
- `lib/commonjs/` — CJS for Node/test environments
- `lib/module/` — ES modules for bundlers
- `lib/typescript/` — `.d.ts` declaration files

The `react-native` field in package.json points to `src/index` so Metro uses the raw source.

### Key API contract dependency

`cashfree-pg-api-contract` (pinned exactly to v2.2.0) provides the TypeScript types and payment session contract shared between the JS layer and native modules. Payment objects (e.g., `CFDropCheckoutPayment`, `CFWebCheckoutPayment`, `CFCardPayment`) come from this package.

**PPI wallet types** (added in v2.2.0): `CFPPIWallet` (camelCase `phone`, `walletId`, `userId`, `cfSubWalletId`, optional `provider`/`channel`) and `CFPPIWalletPayment(session, wallet)`, consumed by `doPPIWalletPayment`. Bumping the contract pin means merchants who list the contract themselves must bump in step, or `makePayment`'s `instanceof` routing sees two copies.

**Subscription types** (added in contract v2.1.0):
- `CFSubscriptionSession` — session object with `subscription_session_id`, `subscription_id`, and `CFEnvironment`
- `CFSubscriptionCheckoutPayment` — web checkout flow for subscriptions
- `CFSubsCardPayment` — card-based subscription payment (element flow)
- `CFSubsUPIPayment` — UPI-based subscription payment (element flow)
- `CFSubsNBPayment` — net banking subscription payment (`CFSubsNB` holds bank details, element flow)

**Subscription element payment routing** (`makeSubsPayment`):
```
CFPaymentGatewayService.makeSubsPayment(payment)
  ↓ identifies type (CFSubsUPIPayment | CFSubsCardPayment | CFSubsNBPayment)
  ↓ calls native: doSubsUPIPayment / doSubsCardPayment / doSubsNBPayment
  ↓ emits cfSuccess / cfFailure events
```

**Shared sample screens** (used by all three sample apps):
- `sampleApps/shared/PGScreen.tsx` — demonstrates standard payment flows (drop checkout, web, UPI, card, net banking) and the PPI wallet flow. Every section is a `CollapsibleSection` (Session, Checkout, Response open by default; payment-method cards collapsed).
  - **PPI Wallet section:** "Create PPI Order" creates the order with `PPI_SANDBOX_CLIENT_ID` / `PPI_SANDBOX_CLIENT_SECRET` (a sandbox merchant with PPI enabled; the default sample merchant is not), sending `customer_phone` from the PPI phone field plus `wallet_details`; "PPI Wallet Payment" calls `doPPIWalletPayment` with the screen's session. Both log `[PPI]` request/response lines. The credentials and phone are committed **empty** (public repo) — fill them locally, never commit them. Sandbox success returns `action: "link"` with `data.url`.
- `sampleApps/shared/CollapsibleSection.tsx` — expand/collapse card used by `PGScreen` and `SubscriptionScreen`.
- `sampleApps/shared/SubscriptionScreen.tsx` — demonstrates subscription flows: web checkout, card element (PCI), card element (NonPCI via `CFSubsCard`), net banking element, UPI intent. All sections are wrapped in the shared `CollapsibleSection`. Key behaviours:
  - `showAlert(message)` — module-level helper that wraps `Alert.alert('Response', message)`. Used for all payment responses.
  - `onVerify` / `onError` callbacks call `showAlert()` with the result. `onVerify` also clears the `upiScheme` state so the UPI input is reset after a successful payment.
  - **Auto-create on mount:** `createSubscription()` is called in `componentDidMount`, so a subscription order is created as soon as the screen loads. The "Create Subscription" button still works to refresh/retry.
  - UPI intent: a `upiScheme` text input is shown above the "Pay with UPI Intent" button.
    - If the field has a value, pressing the button calls `_doSubsUpiPayment` directly with that scheme (no sheet shown).
    - If the field is empty, `getInstalledUpiApps()` is called and a `Modal` + `FlatList` bottom sheet is shown. Falls back to hardcoded `[tez://, phonepe://, paytmmp://, bhim://]` if the list is empty or the call fails.
    - On selecting from the sheet, `upiScheme` is populated with the selected `appPackage` for reference.
    - `appPackage` passed to `CFUPI(UPIMode.INTENT, appPackage)` must use the `scheme://` format (e.g. `'tez://'`).
  - **NonPCI card section:** `createCFSubsCard()` builds a `CustomSubsCardInput` (wraps `CFSubsCard`) in the constructor with a placeholder session and stores it as `this.cfSubsCardInstance`. `handleSubsCardInput` receives the JSON callback on each keystroke and updates `subsCardNetwork` state to show the detected card network logo. `_startSubsCardPaymentNonPCI` calls `this.subsCardRef.current.doSubscriptionPayment(elementCard)` using the session already held inside the component; `doSubscriptionPaymentWithNewSession` is available when a fresh session is needed.
  - Pre-filled test data: card `4400060119105004`, expiry `09/30`, CVV `123`; NB account `123456789`, bank `UTIB`, type `SAVINGS`.

## Sample apps

Three apps live under `sampleApps/`, all autolinking the SDK from the repo root
via each app's `react-native.config.js` (so they exercise `src/`, not the
published npm package). See [sampleApps/README.md](sampleApps/README.md) for the
boundary-instrumentation methodology.

| App | RN | Architecture |
|---|---|---|
| `OldArchSample` | 0.73.11 | old arch — control (was `example/`) |
| `NewArchSample` | 0.81.5 | new arch, bridgeless — repro target |
| `ExpoSample` | 0.85.3 / Expo 56 | new arch only (Expo 55+ has no legacy arch) |

**Metro singleton pinning is load-bearing, not hygiene.** Each app pins `react`,
`react-native` and `cashfree-pg-api-contract` to one copy and blocks the repo
root's `node_modules`. Two copies of the contract package make
`cfPayment instanceof CFUPIPayment` (in `makePayment`, `src/index.ts`) return `false`;
`makePayment` then silently falls through to its else branch and never calls
native — no UPI app, no callback, Pay button resets. That is indistinguishable
from a real native failure, so duplicate copies can manufacture a false
reproduction.

**`setCallback` must be registered exactly once.** Each `setCallback` call in
`src/index.ts` adds its own `cfSuccess`/`cfFailure` listeners, so registering
twice (e.g. at app root *and* in a screen) delivers every result twice. The
shared screens register once, in the screen that owns the UI feedback. Root
registration is not needed for reliability — the Android module re-registers
natively before every payment.

## Development conventions

- **TypeScript strict mode** enabled; avoid `any`.
- **Prettier + ESLint** (`@react-native-community` config) enforced via pre-commit hooks (Husky + lint-staged).
- **Commit messages** must follow Conventional Commits (enforced by commitlint).
- **Versioning:** `package.json` `version` is the RN SDK version (the podspec and JS `version` field read it; JS sends it on every payment). `versionNumber` in `ios/Swift/CashfreePgApi.swift` reads `CashfreeNativeVersion.value` (`ios/Swift/CashfreeNativeVersion.swift`) and tracks the **native iOS SDK** version (used in the `setPlatform` tag), not the RN version — bump it only with a native SDK bump, together with the `CashfreePG` pod, the `Package.swift` pin and the `com.cashfree.pg:api` Gradle version.
- **Source tag** (what each payment reports as its origin; the backend stores it): `{sdk}-{flavour}-{native SDK version}-{RN SDK version}-{device}-...`, for example `irnx-e-2.6.0-3.1.1-m-s-x-i-18.2` on iOS and `arnx-e-2.8.1-3.1.1-...` on Android. Flavours match Android's `CFSDKFlavour`: `d` drop, `i` UPI intent, `c` web checkout, `e` element (iOS subscription checkout keeps `sbc`).
  - iOS builds the whole string in `CashfreePgApi.swift`: every flow must call `setPlatform`, or the native SDK reports the payment as a plain native iOS one (`iosx-...`). Slot 4 is `CashfreeRNVersion.value` (`ios/Swift/CashfreeRNVersion.swift`).
  - Android: the native SDK builds the string. The module constructor calls `CFSDKFramework.REACT_NATIVE.withVersion(BuildConfig.RN_SDK_VERSION)` once, before any payment (each payment snapshots the tag when its framework and flavour are set). `android/build.gradle` reads `RN_SDK_VERSION` from `package.json`, so Android needs no bump.
  - Never log payment payloads (session IDs, VPAs, card data) on either platform; a jest test guards the Android module.
- **No `.js` copies in `src/`.** Metro resolves `.js` before `.ts`, so a stale `src/**/*.js` next to its `.ts` silently shadows it (the pre-3.0 `index.js` would resolve the old `NativeModules` code instead of the TurboModule). `src/` is TypeScript only; Metro and Jest read the `.ts` directly.
- Build artifacts in `lib/` are **generated, not committed** — `lib/` is gitignored. The `prepare` script (`bob build`) regenerates it before `npm publish` and before git-dependency installs, so it is always present in the published tarball. Verify with `npm pack`.

## Releasing 3.x

Two release lines ship side by side:

| Line | Branch | npm dist-tag | Install |
|---|---|---|---|
| 2.x | `master` | `latest` (default) | `npm install react-native-cashfree-pg-sdk` |
| 3.x (TurboModule) | `master_3.x.x` | `turbo` | `npm install react-native-cashfree-pg-sdk@turbo` |

**Every 3.x publish must go to `turbo`, never `latest`.** If a 3.x build became `latest`, every default install would get it — including apps below RN 0.73, which the `>=0.73.0` peer dependency rejects. `package.json` enforces this in two places: `"publishConfig": { "tag": "turbo" }` covers a bare `npm publish`, and `"release-it": { "npm": { "tag": "turbo" } }` covers `yarn release` (release-it always passes `--tag` itself, which would otherwise override `publishConfig`). Still pass `--tag turbo` explicitly as a further guard. npm's dry-run line "Publishing … with tag latest" prints the tag from before `publishConfig` is applied; the tag actually sent is `turbo`.

**When 3.x merges into `master`, remove both `"tag": "turbo"` entries** — in `publishConfig` (keep `registry`) and in `release-it.npm`. Left in, every later release keeps going to `turbo` and `latest` stays on the last 2.x. Then move `latest` with `npm dist-tag add react-native-cashfree-pg-sdk@<3.x version> latest` — `dist-tag` is not affected by `publishConfig`.

1. **Bump.** A native SDK release touches these places (the SPM ones apply to 3.x only):
   - `react-native-cashfree-pg-sdk.podspec` — `CashfreePG`
   - `Package.swift` — `exact:` on `core-ios-sdk`
   - `ios/Swift/CashfreeNativeVersion.swift` — the two version literals (SPM and CocoaPods; the native iOS SDK version, not the RN version). A jest test pins each to its manifest.
   - `android/build.gradle` — `com.cashfree.pg:api`
   - `package.json` — `version`
   - `ios/Swift/CashfreeRNVersion.swift` — the same RN version, on **every** release (Swift cannot read `package.json` under SPM). A jest test fails if it differs from `package.json`.

   A new native method exposed to JS is more than a bump on 3.x: add it to the codegen spec (`src/NativeCashfreePgApi.ts`), the adapter (`ios/CashfreePgApiAdapter.mm`) and `CashfreePgApiModule.java`.
2. **Bring in 2.x first.** After each 2.x release, merge `master` → `master_3.x.x` (merge, not cherry-pick). Then check that no `src/**/*.js` came along — `master` commits them, and one here silently shadows its `.ts` (see above).
3. **Verify.** `yarn test`, `yarn typescript`, `yarn lint`, then build all three sample apps on both platforms, and run `scripts/spm-verify/run.sh` (see Platform-specific notes) for SPM and CocoaPods. On iOS, a changed `CashfreePG` pin needs `pod update CashfreePG` — `pod install` alone keeps the old version from `Podfile.lock`.
4. **Publish and check the tags.**
   ```sh
   npm publish --dry-run --tag turbo   # confirm files, version and "with tag turbo"
   npm publish --tag turbo
   npm view react-native-cashfree-pg-sdk dist-tags   # latest must still be 2.x
   ```
   If `latest` moved by mistake: `npm dist-tag add react-native-cashfree-pg-sdk@<2.x version> latest`.
   The registry can take a few minutes to show a new version (`npm view` may 404 meanwhile).
   Wait until it appears, then check its `gitHead` is the commit you released, before tagging.
5. **Tag and release on GitHub.** Lightweight tag `v<version>` on `master_3.x.x`, then
   `gh release create v<version> --target master_3.x.x --generate-notes --latest=false`
   so GitHub's "Latest" badge stays on the 2.x release.

3.x merges into `master` (and becomes `latest`) only after it has been observed in production for a while.

## Platform-specific notes

- **iOS minimum deployment target:** 13.0 under CocoaPods; the SPM manifest targets iOS 15 (React Native's own SPM floor).
- **Android minSdkVersion:** 21, compileSdkVersion: 35
- When changing the podspec or `build.gradle`, verify **all three** sample apps still build — they span RN 0.73 to 0.85, and the newest is the one that breaks first.
- The native event names (`cfSuccess`, `cfFailure`, `cfEvent`, `cfUpiApps`) must stay in sync between the native emitters and the JS listeners in `src/index.ts`. On iOS, the authoritative list is now the hardcoded array in `supportedEvents` in `ios/CashfreePgApiAdapter.mm` (`CashfreeEventEmitter.swift` was deleted).
- **iOS build cache:** If you get `'CFCardSubsPayment' is unavailable: cannot find Swift declaration for this class` errors, the `XCFrameworkIntermediates` build cache is stale. Fix: `rm -rf sampleApps/*/ios/build/Debug-iphonesimulator/XCFrameworkIntermediates` then rebuild.
- **iOS simulator UPI testing:** To test UPI app selection on simulator, install dummy apps with UPI URL schemes. See script below — uses `xcrun simctl install` with minimal `.app` bundles (binary compiled via `xcrun -sdk iphonesimulator clang`). Use `cat` instead of `cp` to copy binaries (hooks may intercept `cp`).
  ```sh
  # Schemes to cover: tez, phonepe, paytmmp, bhim
  xcrun -sdk iphonesimulator clang -target arm64-apple-ios14.0-simulator main.c -o dummy_bin
  # Then create .app bundle with Info.plist registering CFBundleURLTypes, install with:
  xcrun simctl install <SIMULATOR_ID> DummyApp.app
  ```
- **SPM verification:** `scripts/spm-verify/run.sh --rn <version> --mode spm|pods [--config Debug|Release] [--use-frameworks static|dynamic] [--repo <path>]` packs the repo with `npm pack`, generates a fresh RN app in a scratch directory, builds it for the booted simulator, launches it and checks three log markers (JS to native, native to JS), that the app survives 20 seconds with no new crash report, and (SPM) that all five Cashfree frameworks are embedded. Prints one `RESULT … PASS|FAIL <reason>` line. Not published (outside `files`). Needs a booted simulator and roughly 5 GB free.
- **Mac environment gotchas for the scripts above:**
  - Behind a TLS-intercepting proxy Node needs `NODE_USE_SYSTEM_CA=1` (RN's artifact download otherwise fails with "fetch failed"). Never disable TLS verification.
  - The default `pod` can be broken by user-level Ruby/Homebrew state; run it in a clean environment (`env -i HOME=$HOME PATH=/usr/bin:/bin:/opt/homebrew/bin:<node dir> LANG=en_US.UTF-8 NODE_USE_SYSTEM_CA=1 pod install`).
  - `npm install <folder|tarball>` needs `--ignore-scripts` (the `prepare` script needs `bob`).
  - Generate test apps with plain `react-native init`; `--install-pods false` leaves an SPM-default app half-set-up.
  - Never launch the app under `simctl launch --console` (it ties the app to the launcher), and read the device log with `log show` afterwards, not `log stream` (it attaches too late and misses the first markers).
  - Xcode 27 rejects iOS deployment targets below 15.0, so RN 0.73 pods builds need `IPHONEOS_DEPLOYMENT_TARGET=15.0` on the command line; RN 0.81's `fmt` does not compile with the Xcode 27 compiler.
