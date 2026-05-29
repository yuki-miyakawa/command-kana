#import <Foundation/Foundation.h>

#import "CKInputSourceSwitcher.h"
#import "CKSettings.h"

NS_ASSUME_NONNULL_BEGIN

@interface CKEventTapController : NSObject

- (instancetype)initWithInputSourceSwitcher:(CKInputSourceSwitcher *)inputSourceSwitcher
                                   settings:(CKSettings *)settings NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, readonly, getter=isRunning) BOOL running;
@property (nonatomic, readonly) NSUInteger tapDisabledCount;

- (BOOL)start;
- (void)stop;

@end

NS_ASSUME_NONNULL_END
