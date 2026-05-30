#import "CKEventTapController.h"

#import <ApplicationServices/ApplicationServices.h>
#import <IOKit/hidsystem/IOLLEvent.h>
#import <mach/mach_time.h>

#import "CKLogger.h"

@interface CKEventTapController ()

@property (nonatomic, strong) CKInputSourceSwitcher *inputSourceSwitcher;
@property (nonatomic, strong) CKSettings *settings;
@property (nonatomic) CKCommandState commandState;
@property (nonatomic) CFMachPortRef eventTap;
@property (nonatomic) CFRunLoopSourceRef runLoopSource;
@property (nonatomic, readwrite, getter=isRunning) BOOL running;
@property (nonatomic, readwrite) NSUInteger tapDisabledCount;
@property (nonatomic) BOOL reenableScheduled;

- (void)requestReenableFromCallback;
- (void)handleEventType:(CGEventType)type event:(CGEventRef)event;

@end

static CGEventRef CKEventTapCallback(CGEventTapProxy proxy,
                                     CGEventType type,
                                     CGEventRef event,
                                     void *userInfo);

@implementation CKEventTapController

- (instancetype)initWithInputSourceSwitcher:(CKInputSourceSwitcher *)inputSourceSwitcher
                                   settings:(CKSettings *)settings
{
    self = [super init];
    if (self) {
        _inputSourceSwitcher = inputSourceSwitcher;
        _settings = settings;
        CKCommandStateInit(&_commandState);
    }
    return self;
}

- (void)dealloc
{
    [self stop];
}

- (BOOL)start
{
    if (self.running) {
        return YES;
    }

    CGEventMask mask = CGEventMaskBit(kCGEventFlagsChanged) |
        CGEventMaskBit(kCGEventKeyDown) |
        CGEventMaskBit(kCGEventKeyUp);
    if (self.settings.cancelOnMouseDown) {
        mask |= CGEventMaskBit(kCGEventLeftMouseDown) |
            CGEventMaskBit(kCGEventRightMouseDown) |
            CGEventMaskBit(kCGEventOtherMouseDown);
    }

    self.eventTap = CGEventTapCreate(kCGSessionEventTap,
                                     kCGHeadInsertEventTap,
                                     kCGEventTapOptionDefault,
                                     mask,
                                     CKEventTapCallback,
                                     (__bridge void *)self);
    [CKLogger info:[NSString stringWithFormat:@"event_tap_created=%@",
                    self.eventTap != NULL ? @"true" : @"false"]];
    if (self.eventTap == NULL) {
        [CKLogger error:@"CGEventTapCreate returned NULL"];
        return NO;
    }

    self.runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, self.eventTap, 0);
    if (self.runLoopSource == NULL) {
        [CKLogger error:@"CFMachPortCreateRunLoopSource returned NULL"];
        [self stop];
        return NO;
    }

    CFRunLoopAddSource(CFRunLoopGetMain(), self.runLoopSource, kCFRunLoopCommonModes);
    CGEventTapEnable(self.eventTap, true);
    [CKLogger info:[NSString stringWithFormat:@"event_tap_enabled=%@",
                    CGEventTapIsEnabled(self.eventTap) ? @"true" : @"false"]];
    self.running = YES;
    [CKLogger info:@"event_tap_started"];
    return YES;
}

- (void)stop
{
    if (self.eventTap != NULL) {
        CGEventTapEnable(self.eventTap, false);
    }

    if (self.runLoopSource != NULL) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), self.runLoopSource, kCFRunLoopCommonModes);
        CFRelease(self.runLoopSource);
        self.runLoopSource = NULL;
    }

    if (self.eventTap != NULL) {
        CFRelease(self.eventTap);
        self.eventTap = NULL;
    }

    self.running = NO;
    self.reenableScheduled = NO;
}

- (void)requestReenableFromCallback
{
    self.tapDisabledCount += 1;
    [CKLogger error:[NSString stringWithFormat:@"tap_disabled_count=%lu",
                     (unsigned long)self.tapDisabledCount]];

    if (self.reenableScheduled) {
        return;
    }

    self.reenableScheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self.reenableScheduled = NO;
        if (self.eventTap == NULL) {
            return;
        }

        CGEventTapEnable(self.eventTap, true);
        [CKLogger info:@"event_tap_reenabled"];
    });
}

- (CKCommandEventType)commandEventTypeForFlagsChangedKeyCode:(uint16_t)keyCode
                                                       flags:(CGEventFlags)flags
{
    if (keyCode == CKCommandStateLeftCommandKeyCode) {
        return [self commandEventTypeForCommandKeyState:&_commandState.left
                                          otherKeyState:&_commandState.right
                                             deviceMask:NX_DEVICELCMDKEYMASK
                                        otherDeviceMask:NX_DEVICERCMDKEYMASK
                                                  flags:flags];
    }

    if (keyCode == CKCommandStateRightCommandKeyCode) {
        return [self commandEventTypeForCommandKeyState:&_commandState.right
                                          otherKeyState:&_commandState.left
                                             deviceMask:NX_DEVICERCMDKEYMASK
                                        otherDeviceMask:NX_DEVICELCMDKEYMASK
                                                  flags:flags];
    }

    return CKCommandEventTypeOtherModifierDown;
}

- (CKCommandEventType)commandEventTypeForCommandKeyState:(const CKCommandKeyState *)keyState
                                           otherKeyState:(const CKCommandKeyState *)otherKeyState
                                              deviceMask:(CGEventFlags)deviceMask
                                         otherDeviceMask:(CGEventFlags)otherDeviceMask
                                                   flags:(CGEventFlags)flags
{
    if ((flags & kCGEventFlagMaskCommand) == 0) {
        return CKCommandEventTypeCommandUp;
    }

    if ((flags & deviceMask) != 0) {
        return CKCommandEventTypeCommandDown;
    }

    if ((flags & otherDeviceMask) != 0) {
        return CKCommandEventTypeCommandUp;
    }

    if (!keyState->isDown) {
        return CKCommandEventTypeCommandDown;
    }

    return otherKeyState->isDown
        ? CKCommandEventTypeCommandUp
        : CKCommandEventTypeCommandDown;
}

- (void)handleEventType:(CGEventType)type event:(CGEventRef)event
{
    uint16_t keyCode = 0;
    if (event != NULL) {
        keyCode = (uint16_t)CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    }

    CKCommandEventType commandEventType;
    uint64_t eventMachTime = mach_absolute_time();
    BOOL shouldHandle = YES;
    uint64_t commandDownMachTime = 0;

    switch (type) {
        case kCGEventFlagsChanged:
            commandEventType = [self commandEventTypeForFlagsChangedKeyCode:keyCode
                                                                      flags:CGEventGetFlags(event)];
            if (commandEventType == CKCommandEventTypeOtherModifierDown &&
                !self.settings.cancelOnOtherModifier) {
                return;
            }
            if (commandEventType == CKCommandEventTypeCommandUp) {
                commandDownMachTime = [self downMachTimeForCommandKeyCode:keyCode];
            }
            break;

        case kCGEventKeyDown:
            commandEventType = CKCommandEventTypeKeyDown;
            break;

        case kCGEventKeyUp:
            commandEventType = CKCommandEventTypeKeyUp;
            break;

        case kCGEventLeftMouseDown:
        case kCGEventRightMouseDown:
        case kCGEventOtherMouseDown:
            commandEventType = CKCommandEventTypeKeyDown;
            break;

        default:
            shouldHandle = NO;
            commandEventType = CKCommandEventTypeKeyUp;
            break;
    }

    if (!shouldHandle) {
        return;
    }

    CKCommandAction action = CKCommandStateHandleEvent(&(_commandState),
                                                       commandEventType,
                                                       keyCode,
                                                       eventMachTime);
    if (action == CKCommandActionNone) {
        return;
    }

    double downToUpMs = [CKLogger millisecondsFromMachTime:commandDownMachTime
                                                toMachTime:eventMachTime];
    [CKLogger debug:[NSString stringWithFormat:@"command_down_to_up_ms=%.3f action=%d",
                     downToUpMs,
                     action]];
    if (self.settings.maxTapDurationMs > 0 &&
        downToUpMs > (double)self.settings.maxTapDurationMs) {
        [CKLogger debug:[NSString stringWithFormat:@"candidate_cancel_reason=max_tap_duration duration_ms=%.3f max_ms=%lu",
                         downToUpMs,
                         (unsigned long)self.settings.maxTapDurationMs]];
        return;
    }

    [self.inputSourceSwitcher requestSelectCommandAction:action
                                       commandUpMachTime:eventMachTime];
}

- (uint64_t)downMachTimeForCommandKeyCode:(uint16_t)keyCode
{
    if (keyCode == CKCommandStateLeftCommandKeyCode) {
        return self.commandState.left.downMachTime;
    }

    if (keyCode == CKCommandStateRightCommandKeyCode) {
        return self.commandState.right.downMachTime;
    }

    return 0;
}

@end

static CGEventRef CKEventTapCallback(CGEventTapProxy proxy,
                                     CGEventType type,
                                     CGEventRef event,
                                     void *userInfo)
{
    (void)proxy;
    CKEventTapController *controller = (__bridge CKEventTapController *)userInfo;

    if (type == kCGEventTapDisabledByTimeout ||
        type == kCGEventTapDisabledByUserInput) {
        [controller requestReenableFromCallback];
        return event;
    }

    [controller handleEventType:type event:event];
    return event;
}
