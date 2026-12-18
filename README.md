# react-native-cashfree-pg-sdk

![GitHub](https://img.shields.io/github/license/cashfree/react-native-cashfree-pg-sdk) ![npm](https://img.shields.io/npm/v/react-native-cashfree-pg-sdk) ![npm turbo](https://img.shields.io/npm/v/react-native-cashfree-pg-sdk/turbo?label=npm%40turbo) ![downloads](https://img.shields.io/npm/dm/react-native-cashfree-pg-sdk.svg?style=flat) ![Discord](https://img.shields.io/discord/931125665669972018?label=discord) ![GitHub last commit (branch)](https://img.shields.io/github/last-commit/cashfree/react-native-cashfree-pg-sdk/master) [![install size](https://packagephobia.com/badge?p=react-native-cashfree-pg-sdk)](https://packagephobia.com/result?p=react-native-cashfree-pg-sdk)

[![NPM](https://nodei.co/npm/react-native-cashfree-pg-sdk.svg?data=n,v,u,d)](https://nodei.co/npm/react-native-cashfree-pg-sdk/)

The Cashfree React Native SDK allows you to integrate Cashfree Payment Gateway into your application and start collecting payments from your customers. The React Native SDK has been designed to minimise the complexity of handling and integrating payments in your React Native project.

Click [here](https://docs.cashfree.com/docs/react-native-integration) for more Documentation.

## Installation

This branch is the **3.x line**: the SDK as a TurboModule, for the New and the legacy
architecture. It is published under the npm tag `turbo`; the default (`latest`) install is
still the 2.5.x line.

| Your app | Install | Line |
|---|---|---|
| React Native 0.73 or newer | `react-native-cashfree-pg-sdk@turbo` | 3.x |
| React Native below 0.73 | `react-native-cashfree-pg-sdk` | 2.5.x |

**3.x requires React Native 0.73.0 or newer.** Use 0.73.2+ if you're on the 0.73 line — see
[MIGRATION-3.0.md](docs/MIGRATION-3.0.md) for why, and for upgrading from 2.x.

```sh
npm install react-native-cashfree-pg-sdk@turbo cashfree-pg-api-contract@2.2.0
cd ios && pod install
```

- **Pin `cashfree-pg-api-contract` to exactly 2.2.0**, the version the SDK depends on. Two
  versions installed side by side stop `makePayment` and `makeSubsPayment` from recognising
  payment objects.
- **iOS:** deployment target 13.0 or later. If `pod install` reports that the `CashfreePG`
  constraint changed (upgrading from 2.4.x or earlier), run `pod update CashfreePG`.
- **Android:** autolinked; no extra setup. Rebuild the app after installing.
- **New Architecture:** nothing to enable or configure. The SDK works with it on or off.

### iOS with Swift Package Manager

React Native 0.89 sets up new apps with Swift Package Manager (SPM) instead of CocoaPods, and this
SDK supports both. You need **React Native 0.89 or later**; 0.88.2 also works with SPM turned on.

```sh
npm install react-native-cashfree-pg-sdk@turbo cashfree-pg-api-contract@2.2.0
npx react-native spm update
```

- No `pod install`. The SDK ships a `Package.swift`, which React Native's SPM autolinking picks up.
- New React Native apps use SPM by default; `--skip-spm` keeps CocoaPods. An app created with
  CocoaPods stays on CocoaPods until you run `npx react-native spm add --deintegrate`.
- The native iOS SDK differs by package manager: **2.6.0 under SPM** (from
  [`cashfree/core-ios-sdk`](https://github.com/cashfree/core-ios-sdk)) and **2.5.3 under CocoaPods**,
  the last version published there. CocoaPods trunk is read-only now, so newer native iOS SDK
  versions reach this package through SPM only.
- Android is unchanged.

Tested with Xcode 27.2. **run** means built, launched on the iOS simulator, and a call checked
in both directions between JavaScript and native; **build** means it compiles.

| React Native | Package manager | Debug | Release |
|---|---|---|---|
| 0.89.1 | SPM | run | run |
| 0.89.1 | CocoaPods | | run |
| 0.88.2 | SPM | run | run |
| 0.85.3 (Expo 56) | CocoaPods | | build |
| 0.73.11 | CocoaPods | | build |

Xcode 27 accepts iOS deployment targets from 15.0 only, so the 0.73.11 build used 15.0 and the
iOS 13.0 CocoaPods floor was not exercised.

CocoaPods with `use_frameworks!` is not supported yet: the build stops with
`react_native_cashfree_pg_sdk-Swift.h` not found. Not covered: a real device, and iOS 13 or 14 at
runtime.

### iOS
Add the following code to application's info.plist file.
```xml
<key>LSApplicationCategoryType</key>
<string></string>
<key>LSApplicationQueriesSchemes</key>
<array>
<string>phonepe</string>
<string>tez</string>
<string>paytm</string>
<string>bhim</string>
</array>
```

### Android
This SDK uses Cashfree Android SDK 2.8.1. It depends on `androidx.browser:browser:1.10.0`, which brings in the Kotlin standard library 2.1.20. Your app must build with:

- `compileSdk` 36 or higher
- Android Gradle Plugin 8.9.1 or higher. Use 8.10 or higher, the first release that officially supports API level 36.
- Gradle 8.11.1 or higher (the release notes of each AGP version list the Gradle version it needs)
- Kotlin Gradle plugin 2.1 or higher. A Kotlin 1.x compiler fails with "Module was compiled with an incompatible version of Kotlin" (seen with 1.8.0)

React Native's own Gradle plugin must also work with these versions. In our tests the Gradle plugin of React Native 0.73.5 did not build on Gradle 8.11.1 and did not load with Kotlin Gradle plugin 2.x, so an app on such a React Native version cannot build with Android SDK 2.8.x.

If your app cannot move to these versions yet, stay on 3.0.1, which uses Android SDK 2.7.1, and pin it exactly (`3.0.1`, with no `^` or `~`) so that a later release does not pick up Android SDK 2.8.x.

## Usage

Register the result callback **once**, then start a payment:

```js
import {
  CFErrorResponse,
  CFPaymentGatewayService,
} from 'react-native-cashfree-pg-sdk';
import { CFEnvironment, CFSession } from 'cashfree-pg-api-contract';

useEffect(() => {
  CFPaymentGatewayService.setCallback({
    onVerify(orderID: string) {
      // Payment flow finished — now confirm the order on your server.
    },
    onError(error: CFErrorResponse, orderID: string) {
      console.log(error.getMessage(), orderID);
    },
  });
  return () => CFPaymentGatewayService.removeCallback();
}, []);

function pay(paymentSessionId: string, orderId: string) {
  try {
    const session = new CFSession(paymentSessionId, orderId, CFEnvironment.SANDBOX);
    CFPaymentGatewayService.doWebPayment(session);
  } catch (e: any) {
    console.log(e.message);
  }
}
```

- **Register `setCallback` in exactly one place.** Each registration receives every result, so
  registering twice delivers each callback twice. Pair it with `removeCallback()` if the
  registering component can mount more than once.
- **Confirm payments server-side.** On `onVerify`, check the order with
  `GET /pg/orders/{order_id}` from your server and fulfil only on `order_status: PAID`.

Use `CFEnvironment.PRODUCTION` for live payments.

## Contributing

If you want to contribute please read the [Contributing](CONTRIBUTING.md) guidelines.

## License
<pre>
The Cashfree React Native SDK is licensed under the MIT License.
See the LICENSE file distributed with this work for additional
information regarding copyright ownership.

Except as contained in the LICENSE file, the name(s) of the above copyright
holders shall not be used in advertising or otherwise to promote the sale,
use or other dealings in this Software without prior written authorization.
</pre>
