#import "CKSettings.h"

NSString * const CKSettingsActionNone = @"none";
NSString * const CKSettingsActionEisu = @"eisu";
NSString * const CKSettingsActionKana = @"kana";

static NSString * const CKSettingsKeyLeftCommandAction = @"leftCommandAction";
static NSString * const CKSettingsKeyRightCommandAction = @"rightCommandAction";
static NSString * const CKSettingsKeySwitchingBackend = @"switchingBackend";
static NSString * const CKSettingsKeyEisuInputSourceId = @"eisuInputSourceId";
static NSString * const CKSettingsKeyKanaInputSourceId = @"kanaInputSourceId";
static NSString * const CKSettingsKeyCancelOnOtherModifier = @"cancelOnOtherModifier";
static NSString * const CKSettingsKeyCancelOnMouseDown = @"cancelOnMouseDown";
static NSString * const CKSettingsKeyMaxTapDurationMs = @"maxTapDurationMs";
static NSString * const CKSettingsKeyLaunchAtLogin = @"launchAtLogin";

static NSString * const CKSettingsBackendInputSource = @"inputSource";
static NSString * const CKSettingsBackendSyntheticJISKey = @"syntheticJISKey";

@interface CKSettings ()

@property (nonatomic, strong) NSUserDefaults *userDefaults;
@property (nonatomic, copy, readwrite) NSString *leftCommandAction;
@property (nonatomic, copy, readwrite) NSString *rightCommandAction;
@property (nonatomic, readwrite) CKInputSwitchingBackend switchingBackend;
@property (nonatomic, copy, readwrite) NSString *eisuInputSourceId;
@property (nonatomic, copy, readwrite) NSString *kanaInputSourceId;
@property (nonatomic, readwrite) BOOL cancelOnOtherModifier;
@property (nonatomic, readwrite) BOOL cancelOnMouseDown;
@property (nonatomic, readwrite) NSUInteger maxTapDurationMs;
@property (nonatomic, readwrite) BOOL launchAtLogin;

@end

@implementation CKSettings

+ (void)registerDefaults
{
    NSDictionary<NSString *, id> *defaults = @{
        CKSettingsKeyLeftCommandAction: CKSettingsActionEisu,
        CKSettingsKeyRightCommandAction: CKSettingsActionKana,
        CKSettingsKeySwitchingBackend: CKSettingsBackendSyntheticJISKey,
        CKSettingsKeyEisuInputSourceId: @"com.apple.keylayout.US",
        CKSettingsKeyKanaInputSourceId: @"com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese",
        CKSettingsKeyCancelOnOtherModifier: @YES,
        CKSettingsKeyCancelOnMouseDown: @NO,
        CKSettingsKeyMaxTapDurationMs: @0,
        CKSettingsKeyLaunchAtLogin: @NO,
    };
    [[NSUserDefaults standardUserDefaults] registerDefaults:defaults];
}

- (instancetype)init
{
    return [self initWithUserDefaults:[NSUserDefaults standardUserDefaults]];
}

- (instancetype)initWithUserDefaults:(NSUserDefaults *)userDefaults
{
    self = [super init];
    if (self) {
        _userDefaults = userDefaults;
        _leftCommandAction = [[self.class validActionName:[userDefaults stringForKey:CKSettingsKeyLeftCommandAction]] copy];
        _rightCommandAction = [[self.class validActionName:[userDefaults stringForKey:CKSettingsKeyRightCommandAction]] copy];
        _switchingBackend = [self.class backendFromName:[userDefaults stringForKey:CKSettingsKeySwitchingBackend]];
        _eisuInputSourceId = [[userDefaults stringForKey:CKSettingsKeyEisuInputSourceId] copy] ?: @"";
        _kanaInputSourceId = [[userDefaults stringForKey:CKSettingsKeyKanaInputSourceId] copy] ?: @"";
        _cancelOnOtherModifier = [userDefaults boolForKey:CKSettingsKeyCancelOnOtherModifier];
        _cancelOnMouseDown = [userDefaults boolForKey:CKSettingsKeyCancelOnMouseDown];
        _maxTapDurationMs = (NSUInteger)MAX(0, [userDefaults integerForKey:CKSettingsKeyMaxTapDurationMs]);
        _launchAtLogin = [userDefaults boolForKey:CKSettingsKeyLaunchAtLogin];
    }
    return self;
}

- (void)setLaunchAtLoginEnabled:(BOOL)enabled
{
    self.launchAtLogin = enabled;
    [self.userDefaults setBool:enabled forKey:CKSettingsKeyLaunchAtLogin];
}

- (NSString *)inputSourceIdForActionName:(NSString *)actionName
{
    if ([actionName isEqualToString:CKSettingsActionEisu]) {
        return self.eisuInputSourceId;
    }

    if ([actionName isEqualToString:CKSettingsActionKana]) {
        return self.kanaInputSourceId;
    }

    return @"";
}

+ (NSString *)validActionName:(NSString *)actionName
{
    if ([actionName isEqualToString:CKSettingsActionNone] ||
        [actionName isEqualToString:CKSettingsActionEisu] ||
        [actionName isEqualToString:CKSettingsActionKana]) {
        return actionName;
    }

    return CKSettingsActionNone;
}

+ (CKInputSwitchingBackend)backendFromName:(NSString *)backendName
{
    if ([backendName isEqualToString:CKSettingsBackendSyntheticJISKey]) {
        return CKInputSwitchingBackendSyntheticJISKey;
    }

    return CKInputSwitchingBackendInputSource;
}

@end
