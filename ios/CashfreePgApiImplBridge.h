#import <Foundation/Foundation.h>
#import <React/RCTEventEmitter.h>

NS_ASSUME_NONNULL_BEGIN

// Plain Objective-C face of the Swift implementation (CashfreePgApiImpl).
// CashfreePgApiAdapter.mm is Objective-C++, where the Swift module cannot be
// imported under Swift Package Manager (`@import` is rejected), so every Swift
// call goes through this class, whose .m file owns the Swift import.
@interface CashfreePgApiImplBridge : NSObject

- (void)registerEventEmitter:(RCTEventEmitter *)eventEmitter;

- (void)doPayment:(NSString *)paymentData;
- (void)doUPIPayment:(NSString *)paymentData;
- (void)doWebPayment:(NSString *)paymentData;
- (void)doSubscriptionPayment:(NSString *)paymentData;
- (void)doCardPayment:(NSString *)paymentData;
- (void)doElementUPIPayment:(NSString *)paymentData;
- (void)doElementNBPayment:(NSString *)paymentData;
- (void)doSubsCardPayment:(NSString *)paymentData;
- (void)doSubsUPIPayment:(NSString *)paymentData;
- (void)doSubsNBPayment:(NSString *)paymentData;
- (void)setCallback;
- (void)setEventSubscriber;
- (void)removeEventSubscriber;
- (void)getInstalledUpiApps:(void (^)(NSString *_Nullable apps))completion;

@end

NS_ASSUME_NONNULL_END
