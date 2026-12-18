// This React Native package's version (package.json `version`). It fills the wrapper
// slot of the `setPlatform` tag, after the native iOS SDK version. Swift cannot read
// package.json under Swift Package Manager, so it is a literal: bump it with every
// release. The jest suite fails if it differs from package.json.
enum CashfreeRNVersion {
    static let value = "3.1.1"
}
