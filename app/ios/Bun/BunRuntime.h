#import <Foundation/Foundation.h>
@interface BunRuntime : NSObject
+ (BOOL)enabled;            // NO when launched with -hermes (to compare)
+ (void)startMetrics;
+ (void)install;             // call before creating the React Native factory
+ (void *)createRuntimeFactory;
@end
