#import "CashfreePgApiImplBridge.h"

// CFResponseDelegate lives in CashfreePGCoreSDK's own generated Swift header, a
// separate Clang submodule that a plain module import does not pull in. Import
// it first so the protocol is declared before the Swift header references it.
#import <CashfreePGCoreSDK/CashfreePGCoreSDK-Swift.h>

// The module the generated Swift header belongs to depends on the build system:
// CocoaPods compiles Swift and Objective-C into one module, so the header is a
// file; Swift Package Manager builds the Swift sources as their own module,
// imported by name (CASHFREE_SWIFTPM is defined by Package.swift).
#ifdef CASHFREE_SWIFTPM
@import ReactNativeCashfreePgSdkSwift;
#else
#import "react_native_cashfree_pg_sdk-Swift.h"
#endif

@implementation CashfreePgApiImplBridge {
  CashfreePgApiImpl *_impl;
}

- (instancetype)init
{
  if (self = [super init]) {
    _impl = [CashfreePgApiImpl new];
  }
  return self;
}

- (void)registerEventEmitter:(RCTEventEmitter *)eventEmitter
{
  [[CashfreeEmitter sharedInstance] registerEventEmitterWithEventEmitter:eventEmitter];
}

- (void)doPayment:(NSString *)paymentData { [_impl doPayment:paymentData]; }
- (void)doUPIPayment:(NSString *)paymentData { [_impl doUPIPayment:paymentData]; }
- (void)doWebPayment:(NSString *)paymentData { [_impl doWebPayment:paymentData]; }
- (void)doSubscriptionPayment:(NSString *)paymentData { [_impl doSubscriptionPayment:paymentData]; }
- (void)doCardPayment:(NSString *)paymentData { [_impl doCardPayment:paymentData]; }
- (void)doElementUPIPayment:(NSString *)paymentData { [_impl doElementUPIPayment:paymentData]; }
- (void)doElementNBPayment:(NSString *)paymentData { [_impl doElementNBPayment:paymentData]; }
- (void)doSubsCardPayment:(NSString *)paymentData { [_impl doSubsCardPayment:paymentData]; }
- (void)doSubsUPIPayment:(NSString *)paymentData { [_impl doSubsUPIPayment:paymentData]; }
- (void)doSubsNBPayment:(NSString *)paymentData { [_impl doSubsNBPayment:paymentData]; }
- (void)setCallback { [_impl setCallback]; }
- (void)setEventSubscriber { [_impl setEventSubscriber]; }
- (void)removeEventSubscriber { [_impl removeEventSubscriber]; }

- (void)getInstalledUpiApps:(void (^)(NSString *_Nullable apps))completion
{
  [_impl getInstalledUpiApps:^(NSString *apps) {
    completion(apps);
  }];
}

@end
