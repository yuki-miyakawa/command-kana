#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CKInputSwitchingBackend) {
    CKInputSwitchingBackendInputSource = 0,
    CKInputSwitchingBackendSyntheticJISKey
};

extern NSString * const CKSettingsActionNone;
extern NSString * const CKSettingsActionEisu;
extern NSString * const CKSettingsActionKana;

@interface CKSettings : NSObject

+ (void)registerDefaults;

@property (nonatomic, copy, readonly) NSString *leftCommandAction;
@property (nonatomic, copy, readonly) NSString *rightCommandAction;
@property (nonatomic, readonly) CKInputSwitchingBackend switchingBackend;
@property (nonatomic, copy, readonly) NSString *eisuInputSourceId;
@property (nonatomic, copy, readonly) NSString *kanaInputSourceId;
@property (nonatomic, readonly) BOOL cancelOnOtherModifier;
@property (nonatomic, readonly) BOOL cancelOnMouseDown;
@property (nonatomic, readonly) NSUInteger maxTapDurationMs;
@property (nonatomic, readonly) BOOL launchAtLogin;

- (instancetype)initWithUserDefaults:(NSUserDefaults *)userDefaults NS_DESIGNATED_INITIALIZER;
- (instancetype)init;
- (NSString *)inputSourceIdForActionName:(NSString *)actionName;
- (void)setLaunchAtLoginEnabled:(BOOL)enabled;

@end

NS_ASSUME_NONNULL_END
