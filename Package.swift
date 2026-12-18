// swift-tools-version: 6.0
import PackageDescription

// Swift Package Manager support for React Native's SwiftPM autolinking
// (react-native >= 0.87, where it ships as a preview). CocoaPods users are
// unaffected and keep building through `react-native-cashfree-pg-sdk.podspec`.
//
// React Native resolves this manifest through a symlink at
// `<app>/ios/build/generated/autolinking/libs/ReactNativeCashfreePgSdk`, and
// SwiftPM evaluates relative package paths against that symlink rather than
// `node_modules`. So `../../../../xcframeworks` is `<app>/ios/build/xcframeworks`
// (the prebuilt React Native artifacts) and `../../../ios` is
// `<app>/ios/build/generated/ios` (this app's codegen output). The paths are
// fixed because the symlink location is.
//
// Keep the build settings below in explicitly typed constants: concatenating
// them inline inside `Package(...)` can make the manifest fail to type-check
// ("unable to type-check this expression in reasonable time").

// `RCT_NEW_ARCH_ENABLED`: the SwiftPM path exists only on React Native 0.87+,
// where the New Architecture is the only architecture.
// `CASHFREE_SWIFTPM`: selects the SwiftPM import of the Swift module in
// `ios/CashfreePgApiImplBridge.m` and the native iOS SDK version in Swift.
let defines: [(name: String, value: String?)] = [
    ("RCT_NEW_ARCH_ENABLED", nil),
    ("CASHFREE_SWIFTPM", "1")
]

let cDefines: [CSetting] = defines.map { .define($0.name, to: $0.value) }
let cxxDefines: [CXXSetting] = defines.map { .define($0.name, to: $0.value) }

// DEBUG/NDEBUG must match the prebuilt React.framework's configuration-gated
// C++ ABI, or the Release link fails on anything that includes React headers.
let configurationDefines: [CXXSetting] = [
    .define("DEBUG", .when(configuration: .debug)),
    .define("NDEBUG", .when(configuration: .release))
]

// React Native's own headers, its bundled third-party headers (folly, glog,
// hermes, ...) and this app's codegen output, all served as plain product
// dependencies instead of search paths.
let reactNativeHeaderProducts: [Target.Dependency] = [
    .product(name: "ReactHeaders", package: "ReactNative"),
    .product(name: "ReactNativeHeaders", package: "ReactNative"),
    .product(name: "ReactNativeDependenciesHeaders", package: "ReactNative"),
    .product(name: "ReactAppHeaders", package: "React-GeneratedCode")
]

// The Cashfree iOS SDK is five separate binary frameworks. All five products
// must be linked explicitly. When bumping the version, update the README's
// native-version note in the same change.
let cashfreeProducts: [Target.Dependency] = [
    .product(name: "CashfreePG", package: "core-ios-sdk"),
    .product(name: "CashfreePGUISDK", package: "core-ios-sdk"),
    .product(name: "CashfreePGCoreSDK", package: "core-ios-sdk"),
    .product(name: "CashfreeAnalyticsSDK", package: "core-ios-sdk"),
    .product(name: "CFNetworkSDK", package: "core-ios-sdk")
]

let swiftTargetDependencies: [Target.Dependency] = cashfreeProducts + reactNativeHeaderProducts
let moduleTargetDependencies: [Target.Dependency] =
    ["ReactNativeCashfreePgSdkSwift"] + cashfreeProducts + reactNativeHeaderProducts

let package = Package(
    name: "ReactNativeCashfreePgSdk",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "ReactNativeCashfreePgSdk", targets: ["ReactNativeCashfreePgSdk"])
    ],
    dependencies: [
        .package(name: "ReactNative", path: "../../../../xcframeworks"),
        .package(name: "React-GeneratedCode", path: "../../../ios"),
        .package(url: "https://github.com/cashfree/core-ios-sdk", exact: "2.6.0")
    ],
    targets: [
        // SwiftPM cannot mix Swift with Objective-C(++) in one target, so the
        // Swift implementation builds on its own. The Objective-C(++) target
        // reaches it through `ios/CashfreePgApiImplBridge.m`.
        .target(
            name: "ReactNativeCashfreePgSdkSwift",
            dependencies: swiftTargetDependencies,
            path: "ios/Swift",
            // The podspec compiles these sources in Swift 5 mode; a tools
            // version of 6.0 would otherwise switch them to Swift 6.
            swiftSettings: [.swiftLanguageMode(.v5), .define("CASHFREE_SWIFTPM")]
        ),
        .target(
            name: "ReactNativeCashfreePgSdk",
            dependencies: moduleTargetDependencies,
            path: "ios",
            exclude: [
                "Swift",
                "CashfreePgApi.xcodeproj",
                "CashfreePgApi-Bridging-Header.h"
            ],
            publicHeadersPath: ".",
            cSettings: cDefines,
            cxxSettings: cxxDefines + configurationDefines,
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("UIKit"),
                // Mirrors `s.frameworks = "WebKit"` in the podspec: the checkout
                // UI instantiates WKWebView at runtime.
                .linkedFramework("WebKit")
            ]
        )
    ],
    cxxLanguageStandard: .cxx20
)
