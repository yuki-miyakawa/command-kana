#import <Foundation/Foundation.h>

#import "CKCommandState.h"
#import "CKSettings.h"

NS_ASSUME_NONNULL_BEGIN

@interface CKInputSourceSwitcher : NSObject

- (instancetype)initWithSettings:(CKSettings *)settings NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

@property (nonatomic, copy, readonly) NSArray<NSString *> *availableInputSourceIDs;

- (void)refreshAvailableInputSources;
- (BOOL)validateConfiguredInputSources;
- (void)requestSelectCommandAction:(CKCommandAction)action
                 commandUpMachTime:(uint64_t)commandUpMachTime;

@end

NS_ASSUME_NONNULL_END
