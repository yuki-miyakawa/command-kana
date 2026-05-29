#import "CKInputSourceSwitcher.h"

#import <Carbon/Carbon.h>
#import <CoreGraphics/CoreGraphics.h>
#import <mach/mach_time.h>

#import "CKLogger.h"

@interface CKInputSourceSwitcher ()

@property (nonatomic, strong) CKSettings *settings;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, copy, readwrite) NSArray<NSString *> *availableInputSourceIDs;
@property (nonatomic, strong) NSDictionary<NSString *, id> *inputSourcesByID;

- (NSString *)resolvedInputSourceIdForActionName:(NSString *)actionName;
- (NSArray<NSString *> *)fallbackInputSourceIDsForActionName:(NSString *)actionName;

@end

@implementation CKInputSourceSwitcher

- (instancetype)initWithSettings:(CKSettings *)settings
{
    self = [super init];
    if (self) {
        _settings = settings;
        _queue = dispatch_queue_create("dev.local.CommandKana.input-source-switcher", DISPATCH_QUEUE_SERIAL);
        _availableInputSourceIDs = @[];
        _inputSourcesByID = @{};
        [self refreshAvailableInputSources];
    }
    return self;
}

- (void)refreshAvailableInputSources
{
    CFArrayRef inputSources = TISCreateInputSourceList(NULL, false);
    if (inputSources == NULL) {
        self.availableInputSourceIDs = @[];
        self.inputSourcesByID = @{};
        [CKLogger error:@"TISCreateInputSourceList returned NULL"];
        return;
    }

    NSMutableArray<NSString *> *inputSourceIDs = [NSMutableArray array];
    NSMutableDictionary<NSString *, id> *inputSourcesByID = [NSMutableDictionary dictionary];
    CFIndex count = CFArrayGetCount(inputSources);

    for (CFIndex index = 0; index < count; index++) {
        TISInputSourceRef source = (TISInputSourceRef)CFArrayGetValueAtIndex(inputSources, index);
        NSString *sourceID = (__bridge NSString *)TISGetInputSourceProperty(source, kTISPropertyInputSourceID);
        if (sourceID.length == 0) {
            continue;
        }

        [inputSourceIDs addObject:sourceID];
        inputSourcesByID[sourceID] = (__bridge id)source;
    }

    self.availableInputSourceIDs = [inputSourceIDs copy];
    self.inputSourcesByID = [inputSourcesByID copy];
    CFRelease(inputSources);
}

- (BOOL)validateConfiguredInputSources
{
    if (self.settings.switchingBackend != CKInputSwitchingBackendInputSource) {
        return YES;
    }

    NSString *eisuInputSourceId = [self resolvedInputSourceIdForActionName:CKSettingsActionEisu];
    NSString *kanaInputSourceId = [self resolvedInputSourceIdForActionName:CKSettingsActionKana];
    BOOL hasEisu = eisuInputSourceId.length > 0;
    BOOL hasKana = kanaInputSourceId.length > 0;

    if (!hasEisu || !hasKana) {
        [CKLogger error:[NSString stringWithFormat:@"Configured input source missing. eisu=%@ found=%@ kana=%@ found=%@ available=%@",
                         self.settings.eisuInputSourceId,
                         hasEisu ? @"YES" : @"NO",
                         self.settings.kanaInputSourceId,
                         hasKana ? @"YES" : @"NO",
                         [self.availableInputSourceIDs componentsJoinedByString:@", "]]];
        return NO;
    }

    return YES;
}

- (void)requestSelectCommandAction:(CKCommandAction)action
                 commandUpMachTime:(uint64_t)commandUpMachTime
{
    NSString *actionName = [self actionNameForCommandAction:action];
    if ([actionName isEqualToString:CKSettingsActionNone]) {
        return;
    }

    uint64_t actionRequestMachTime = mach_absolute_time();
    double requestLatencyUs = [CKLogger microsecondsFromMachTime:commandUpMachTime
                                                      toMachTime:actionRequestMachTime];
    [CKLogger debug:[NSString stringWithFormat:@"command_up_to_action_request_us=%.3f action=%@",
                     requestLatencyUs,
                     actionName]];

    dispatch_async(self.queue, ^{
        uint64_t switchStartMachTime = mach_absolute_time();
        BOOL success = NO;
        if (self.settings.switchingBackend == CKInputSwitchingBackendSyntheticJISKey) {
            success = [self postSyntheticJISKeyForActionName:actionName];
        } else {
            success = [self selectInputSourceForActionName:actionName];
        }

        uint64_t switchEndMachTime = mach_absolute_time();
        double elapsedMs = [CKLogger millisecondsFromMachTime:switchStartMachTime
                                                   toMachTime:switchEndMachTime];
        if (success) {
            [CKLogger debug:[NSString stringWithFormat:@"action_request_to_select_return_ms=%.3f action=%@",
                             elapsedMs,
                             actionName]];
        } else {
            [CKLogger error:[NSString stringWithFormat:@"input_source_action_failed action=%@", actionName]];
        }
    });
}

- (NSString *)actionNameForCommandAction:(CKCommandAction)action
{
    switch (action) {
        case CKCommandActionEisu:
            return self.settings.leftCommandAction;

        case CKCommandActionKana:
            return self.settings.rightCommandAction;

        case CKCommandActionNone:
            return CKSettingsActionNone;
    }
}

- (BOOL)selectInputSourceForActionName:(NSString *)actionName
{
    NSString *inputSourceId = [self resolvedInputSourceIdForActionName:actionName];
    if (inputSourceId.length == 0) {
        return NO;
    }

    TISInputSourceRef source = (__bridge TISInputSourceRef)self.inputSourcesByID[inputSourceId];
    if (source == NULL) {
        [self refreshAvailableInputSources];
        source = (__bridge TISInputSourceRef)self.inputSourcesByID[inputSourceId];
    }

    if (source == NULL) {
        [CKLogger error:[NSString stringWithFormat:@"input_source_not_found id=%@ available=%@",
                         inputSourceId,
                         [self.availableInputSourceIDs componentsJoinedByString:@", "]]];
        return NO;
    }

    OSStatus status = TISSelectInputSource(source);
    if (status != noErr) {
        [CKLogger error:[NSString stringWithFormat:@"TISSelectInputSource failed id=%@ status=%d",
                         inputSourceId,
                         (int)status]];
        return NO;
    }

    return YES;
}

- (NSString *)resolvedInputSourceIdForActionName:(NSString *)actionName
{
    NSString *configuredInputSourceId = [self.settings inputSourceIdForActionName:actionName];
    if (configuredInputSourceId.length > 0 &&
        self.inputSourcesByID[configuredInputSourceId] != nil) {
        return configuredInputSourceId;
    }

    NSArray<NSString *> *fallbackInputSourceIDs = [self fallbackInputSourceIDsForActionName:actionName];
    for (NSString *fallbackInputSourceId in fallbackInputSourceIDs) {
        if (self.inputSourcesByID[fallbackInputSourceId] != nil) {
            [CKLogger info:[NSString stringWithFormat:@"input_source_resolved action=%@ configured=%@ resolved=%@",
                            actionName,
                            configuredInputSourceId,
                            fallbackInputSourceId]];
            return fallbackInputSourceId;
        }
    }

    return configuredInputSourceId;
}

- (NSArray<NSString *> *)fallbackInputSourceIDsForActionName:(NSString *)actionName
{
    if ([actionName isEqualToString:CKSettingsActionEisu]) {
        return @[
            @"com.apple.keylayout.ABC",
            @"com.apple.keylayout.US",
        ];
    }

    if ([actionName isEqualToString:CKSettingsActionKana]) {
        return @[
            @"com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese",
            @"com.apple.inputmethod.ironwood",
            @"com.apple.inputmethod.Japanese",
            @"com.google.inputmethod.Japanese",
        ];
    }

    return @[];
}

- (BOOL)postSyntheticJISKeyForActionName:(NSString *)actionName
{
    CGKeyCode keyCode = 0;
    if ([actionName isEqualToString:CKSettingsActionEisu]) {
        keyCode = kVK_JIS_Eisu;
    } else if ([actionName isEqualToString:CKSettingsActionKana]) {
        keyCode = kVK_JIS_Kana;
    } else {
        return NO;
    }

    CGEventRef keyDown = CGEventCreateKeyboardEvent(NULL, keyCode, true);
    CGEventRef keyUp = CGEventCreateKeyboardEvent(NULL, keyCode, false);
    if (keyDown == NULL || keyUp == NULL) {
        if (keyDown != NULL) {
            CFRelease(keyDown);
        }
        if (keyUp != NULL) {
            CFRelease(keyUp);
        }
        return NO;
    }

    CGEventSetFlags(keyDown, 0);
    CGEventSetFlags(keyUp, 0);
    CGEventPost(kCGSessionEventTap, keyDown);
    CGEventPost(kCGSessionEventTap, keyUp);
    CFRelease(keyDown);
    CFRelease(keyUp);

    return YES;
}

@end
