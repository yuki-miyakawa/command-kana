#import "CKLogger.h"

#import <os/log.h>
#import <mach/mach_time.h>

@implementation CKLogger

+ (os_log_t)log
{
    static os_log_t log;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        log = os_log_create("dev.local.CommandKana", "CommandKana");
    });
    return log;
}

+ (void)debug:(NSString *)message
{
#if DEBUG
    os_log_debug([self log], "%{public}@", message);
#endif
}

+ (void)info:(NSString *)message
{
    os_log_info([self log], "%{public}@", message);
}

+ (void)error:(NSString *)message
{
    os_log_error([self log], "%{public}@", message);
}

+ (double)millisecondsFromMachTime:(uint64_t)startMachTime toMachTime:(uint64_t)endMachTime
{
    return [self nanosecondsFromMachTime:startMachTime toMachTime:endMachTime] / 1000000.0;
}

+ (double)microsecondsFromMachTime:(uint64_t)startMachTime toMachTime:(uint64_t)endMachTime
{
    return [self nanosecondsFromMachTime:startMachTime toMachTime:endMachTime] / 1000.0;
}

+ (double)nanosecondsFromMachTime:(uint64_t)startMachTime toMachTime:(uint64_t)endMachTime
{
    if (endMachTime < startMachTime) {
        return 0;
    }

    static mach_timebase_info_data_t timebaseInfo;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        (void)mach_timebase_info(&timebaseInfo);
    });

    uint64_t elapsed = endMachTime - startMachTime;
    return ((double)elapsed * (double)timebaseInfo.numer) / (double)timebaseInfo.denom;
}

@end
