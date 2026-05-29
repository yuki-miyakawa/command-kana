#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CKLogger : NSObject

+ (void)debug:(NSString *)message;
+ (void)info:(NSString *)message;
+ (void)error:(NSString *)message;
+ (double)millisecondsFromMachTime:(uint64_t)startMachTime toMachTime:(uint64_t)endMachTime;
+ (double)microsecondsFromMachTime:(uint64_t)startMachTime toMachTime:(uint64_t)endMachTime;

@end

NS_ASSUME_NONNULL_END
