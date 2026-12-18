// The native iOS SDK version this build links against. It feeds the `setPlatform`
// tag, so it must match what is actually linked: Swift Package Manager resolves
// `core-ios-sdk` at the exact version pinned in Package.swift, CocoaPods resolves
// the `CashfreePG` pin in the podspec. `CASHFREE_SWIFTPM` is defined by Package.swift.
// Keep each literal in step with its pin; the jest suite checks both.
enum CashfreeNativeVersion {
    #if CASHFREE_SWIFTPM
    static let value = "2.6.0"
    #else
    static let value = "2.5.3"
    #endif
}
