#import <XCTest/XCTest.h>

#import <ApplicationServices/ApplicationServices.h>
#import <IOKit/hidsystem/IOLLEvent.h>

#import "CKCommandState.h"
#import "CKEventTapController.h"

@interface CKEventTapController (Testing)

- (CKCommandEventType)commandEventTypeForFlagsChangedKeyCode:(uint16_t)keyCode
                                                       flags:(CGEventFlags)flags;

@end

@interface CKCommandStateTests : XCTestCase

@end

@implementation CKCommandStateTests

static const uint16_t CKTestCKeyCode = 8;
static const uint16_t CKTestShiftKeyCode = 56;

static CKEventTapController *CKTestEventTapController(void)
{
    [CKSettings registerDefaults];
    NSUserDefaults *userDefaults = [[NSUserDefaults alloc] initWithSuiteName:[[NSUUID UUID] UUIDString]];
    CKSettings *settings = [[CKSettings alloc] initWithUserDefaults:userDefaults];
    CKInputSourceSwitcher *switcher = [[CKInputSourceSwitcher alloc] initWithSettings:settings];
    return [[CKEventTapController alloc] initWithInputSourceSwitcher:switcher
                                                            settings:settings];
}

- (void)testInitClearsState
{
    CKCommandState state = {
        .left = {
            .isDown = true,
            .candidate = true,
            .canceled = true,
            .downMachTime = 10,
            .lastEventMachTime = 20,
        },
        .right = {
            .isDown = true,
            .candidate = true,
            .canceled = true,
            .downMachTime = 30,
            .lastEventMachTime = 40,
        },
        .anyNonCommandModifierDuringCandidate = true,
        .anyNonModifierKeyDuringCandidate = true,
        .simultaneousCommandSession = true,
    };

    CKCommandStateInit(&state);

    XCTAssertFalse(state.left.isDown);
    XCTAssertFalse(state.left.candidate);
    XCTAssertFalse(state.left.canceled);
    XCTAssertEqual(state.left.downMachTime, 0);
    XCTAssertEqual(state.left.lastEventMachTime, 0);
    XCTAssertFalse(state.right.isDown);
    XCTAssertFalse(state.right.candidate);
    XCTAssertFalse(state.right.canceled);
    XCTAssertEqual(state.right.downMachTime, 0);
    XCTAssertEqual(state.right.lastEventMachTime, 0);
    XCTAssertFalse(state.anyNonCommandModifierDuringCandidate);
    XCTAssertFalse(state.anyNonModifierKeyDuringCandidate);
    XCTAssertFalse(state.simultaneousCommandSession);
}

- (void)testLaunchAtLoginSettingPersists
{
    NSUserDefaults *userDefaults = [[NSUserDefaults alloc] initWithSuiteName:[[NSUUID UUID] UUIDString]];
    CKSettings *settings = [[CKSettings alloc] initWithUserDefaults:userDefaults];

    [settings setLaunchAtLoginEnabled:YES];

    XCTAssertTrue(settings.launchAtLogin);
    XCTAssertTrue([userDefaults boolForKey:@"launchAtLogin"]);
}

- (void)testLeftCommandSinglePressReturnsEisu
{
    CKCommandState state;
    CKCommandStateInit(&state);

    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateLeftCommandKeyCode,
                                             1),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateLeftCommandKeyCode,
                                             2),
                   CKCommandActionEisu);
}

- (void)testRightCommandSinglePressReturnsKana
{
    CKCommandState state;
    CKCommandStateInit(&state);

    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateRightCommandKeyCode,
                                             1),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateRightCommandKeyCode,
                                             2),
                   CKCommandActionKana);
}

- (void)testCommandCDoesNotReturnAction
{
    CKCommandState state;
    CKCommandStateInit(&state);

    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateLeftCommandKeyCode,
                                             1),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeKeyDown,
                                             CKTestCKeyCode,
                                             2),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateLeftCommandKeyCode,
                                             3),
                   CKCommandActionNone);
}

- (void)testCommandShiftDoesNotReturnAction
{
    CKCommandState state;
    CKCommandStateInit(&state);

    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateRightCommandKeyCode,
                                             1),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeOtherModifierDown,
                                             CKTestShiftKeyCode,
                                             2),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateRightCommandKeyCode,
                                             3),
                   CKCommandActionNone);
}

- (void)testSimultaneousLeftAndRightCommandDoesNotReturnAction
{
    CKCommandState state;
    CKCommandStateInit(&state);

    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateLeftCommandKeyCode,
                                             1),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateRightCommandKeyCode,
                                             2),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateLeftCommandKeyCode,
                                             3),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateRightCommandKeyCode,
                                             4),
                   CKCommandActionNone);
}

- (void)testCommandReleaseOnlyDoesNotReturnAction
{
    CKCommandState state;
    CKCommandStateInit(&state);

    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateLeftCommandKeyCode,
                                             1),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateRightCommandKeyCode,
                                             2),
                   CKCommandActionNone);
}

- (void)testRepeatedCommandDownDoesNotReturnMultipleActions
{
    CKCommandState state;
    CKCommandStateInit(&state);

    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateLeftCommandKeyCode,
                                             1),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateLeftCommandKeyCode,
                                             2),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateLeftCommandKeyCode,
                                             3),
                   CKCommandActionEisu);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateLeftCommandKeyCode,
                                             4),
                   CKCommandActionNone);
}

- (void)testRepeatedCommandDownAfterCancelDoesNotRestoreCandidate
{
    CKCommandState state;
    CKCommandStateInit(&state);

    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateRightCommandKeyCode,
                                             1),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeKeyDown,
                                             CKTestCKeyCode,
                                             2),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandDown,
                                             CKCommandStateRightCommandKeyCode,
                                             3),
                   CKCommandActionNone);
    XCTAssertEqual(CKCommandStateHandleEvent(&state,
                                             CKCommandEventTypeCommandUp,
                                             CKCommandStateRightCommandKeyCode,
                                             4),
                   CKCommandActionNone);
}

- (void)testFlagsChangedCommandReleaseWithoutPriorStateReturnsCommandUp
{
    CKEventTapController *controller = CKTestEventTapController();

    XCTAssertEqual([controller commandEventTypeForFlagsChangedKeyCode:CKCommandStateLeftCommandKeyCode
                                                                flags:0],
                   CKCommandEventTypeCommandUp);
    XCTAssertEqual([controller commandEventTypeForFlagsChangedKeyCode:CKCommandStateRightCommandKeyCode
                                                                flags:0],
                   CKCommandEventTypeCommandUp);
}

- (void)testFlagsChangedCommandPressUsesDeviceSpecificFlags
{
    CKEventTapController *controller = CKTestEventTapController();

    XCTAssertEqual([controller commandEventTypeForFlagsChangedKeyCode:CKCommandStateLeftCommandKeyCode
                                                                flags:kCGEventFlagMaskCommand | NX_DEVICELCMDKEYMASK],
                   CKCommandEventTypeCommandDown);
    XCTAssertEqual([controller commandEventTypeForFlagsChangedKeyCode:CKCommandStateRightCommandKeyCode
                                                                flags:kCGEventFlagMaskCommand | NX_DEVICERCMDKEYMASK],
                   CKCommandEventTypeCommandDown);
}

@end
