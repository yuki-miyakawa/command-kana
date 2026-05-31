//
//  AppDelegate.m
//  CommandKana
//
//  Created by yuki on 2026/05/29.
//

#import "AppDelegate.h"

#import <ApplicationServices/ApplicationServices.h>
#import <ServiceManagement/ServiceManagement.h>

#import "CKEventTapController.h"
#import "CKInputSourceSwitcher.h"
#import "CKLogger.h"
#import "CKSettings.h"

@interface AppDelegate () <NSMenuDelegate>

@property (nonatomic, strong) CKSettings *settings;
@property (nonatomic, strong) CKInputSourceSwitcher *inputSourceSwitcher;
@property (nonatomic, strong) CKEventTapController *eventTapController;
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) NSMenuItem *statusMenuItem;
@property (nonatomic, strong) NSMenuItem *launchAtLoginMenuItem;

@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)aNotification {
    (void)aNotification;

    if (NSClassFromString(@"XCTestCase") != Nil) {
        return;
    }

    [CKSettings registerDefaults];
    self.settings = [[CKSettings alloc] init];
    self.inputSourceSwitcher = [[CKInputSourceSwitcher alloc] initWithSettings:self.settings];
    [self.inputSourceSwitcher validateConfiguredInputSources];
    self.eventTapController = [[CKEventTapController alloc] initWithInputSourceSwitcher:self.inputSourceSwitcher
                                                                               settings:self.settings];
    [self buildStatusMenu];
    [self refreshLaunchAtLoginMenuItem];

    if (![self isAccessibilityTrustedWithPrompt:YES]) {
        [self updateStatusTitle:@"Command Kana: Permission Required"];
        return;
    }

    [self startEventTap];
}


- (void)applicationWillTerminate:(NSNotification *)aNotification {
    (void)aNotification;
    [self.eventTapController stop];
}


- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)app {
    return YES;
}

- (void)buildStatusMenu
{
    self.statusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    self.statusItem.button.title = @"⌘";

    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Command Kana"];
    menu.delegate = self;
    self.statusMenuItem = [[NSMenuItem alloc] initWithTitle:@"Command Kana: Starting"
                                                     action:nil
                                              keyEquivalent:@""];
    [self.statusMenuItem setEnabled:NO];
    [menu addItem:self.statusMenuItem];
    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *openSettingsItem = [[NSMenuItem alloc] initWithTitle:@"Open Accessibility Settings"
                                                              action:@selector(openAccessibilitySettings:)
                                                       keyEquivalent:@""];
    openSettingsItem.target = self;
    [menu addItem:openSettingsItem];

    NSMenuItem *retryItem = [[NSMenuItem alloc] initWithTitle:@"Check Permission Again"
                                                       action:@selector(checkPermissionAgain:)
                                                keyEquivalent:@""];
    retryItem.target = self;
    [menu addItem:retryItem];

    [menu addItem:[NSMenuItem separatorItem]];
    self.launchAtLoginMenuItem = [[NSMenuItem alloc] initWithTitle:@"Launch at Login"
                                                            action:@selector(toggleLaunchAtLogin:)
                                                     keyEquivalent:@""];
    self.launchAtLoginMenuItem.target = self;
    [menu addItem:self.launchAtLoginMenuItem];

    [menu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"Quit"
                                                      action:@selector(quit:)
                                               keyEquivalent:@"q"];
    quitItem.target = self;
    [menu addItem:quitItem];

    self.statusItem.menu = menu;
}

- (void)menuWillOpen:(NSMenu *)menu
{
    (void)menu;
    [self refreshLaunchAtLoginMenuItem];
}

- (BOOL)isAccessibilityTrustedWithPrompt:(BOOL)prompt
{
    NSDictionary *options = @{
        (__bridge NSString *)kAXTrustedCheckOptionPrompt: @(prompt),
    };
    BOOL trusted = AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
    [CKLogger info:[NSString stringWithFormat:@"accessibility_trusted=%@",
                    trusted ? @"true" : @"false"]];
    return trusted;
}

- (void)startEventTap
{
    if ([self.eventTapController start]) {
        [self updateStatusTitle:@"Command Kana: Running"];
    } else {
        [self updateStatusTitle:@"Command Kana: Event Tap Failed"];
        [self showAccessibilityPermissionAlert];
    }
}

- (void)updateStatusTitle:(NSString *)title
{
    self.statusMenuItem.title = title;
}

- (SMAppServiceStatus)launchAtLoginStatus
{
    return SMAppService.mainAppService.status;
}

- (BOOL)isLaunchAtLoginEnabled
{
    SMAppServiceStatus status = [self launchAtLoginStatus];
    return status == SMAppServiceStatusEnabled || status == SMAppServiceStatusRequiresApproval;
}

- (void)refreshLaunchAtLoginMenuItem
{
    SMAppServiceStatus status = [self launchAtLoginStatus];
    self.launchAtLoginMenuItem.enabled = status != SMAppServiceStatusNotFound;

    if (status == SMAppServiceStatusRequiresApproval) {
        self.launchAtLoginMenuItem.title = @"Launch at Login (Needs Approval)";
        self.launchAtLoginMenuItem.state = NSControlStateValueMixed;
    } else {
        self.launchAtLoginMenuItem.title = @"Launch at Login";
        self.launchAtLoginMenuItem.state = status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    }

    [self.settings setLaunchAtLoginEnabled:[self isLaunchAtLoginEnabled]];
}

- (void)toggleLaunchAtLogin:(id)sender
{
    (void)sender;

    BOOL shouldEnable = ![self isLaunchAtLoginEnabled];
    NSError *error = nil;
    BOOL succeeded = NO;

    if (shouldEnable) {
        succeeded = [SMAppService.mainAppService registerAndReturnError:&error];
    } else {
        succeeded = [SMAppService.mainAppService unregisterAndReturnError:&error];
    }

    [self refreshLaunchAtLoginMenuItem];

    if (!succeeded) {
        [self showLaunchAtLoginAlertWithMessage:@"Could not update the login item setting."
                              informativeText:error.localizedDescription ?: @"Open System Settings and update Command Kana under General > Login Items."];
        return;
    }

    if ([self launchAtLoginStatus] == SMAppServiceStatusRequiresApproval) {
        [self showLaunchAtLoginAlertWithMessage:@"Command Kana needs approval to launch at login."
                              informativeText:@"Open System Settings and allow Command Kana under General > Login Items."];
    }
}

- (void)showLaunchAtLoginAlertWithMessage:(NSString *)message
                          informativeText:(NSString *)informativeText
{
    [NSApp activateIgnoringOtherApps:YES];

    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = message;
    alert.informativeText = informativeText;
    [alert addButtonWithTitle:@"Open System Settings"];
    [alert addButtonWithTitle:@"Later"];

    NSModalResponse response = [alert runModal];
    if (response == NSAlertFirstButtonReturn) {
        [self openLoginItemsSettings:nil];
    }
}

- (void)openLoginItemsSettings:(id)sender
{
    (void)sender;
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.LoginItems-Settings.extension"];
    [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)showAccessibilityPermissionAlert
{
    [CKLogger error:@"accessibility_permission_required"];
    [NSApp activateIgnoringOtherApps:YES];

    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Command Kana requires Accessibility permission to monitor Command key events.";
    alert.informativeText = @"Open System Settings and allow Command Kana under Privacy & Security > Accessibility. Restart or choose Check Permission Again after allowing it.";
    [alert addButtonWithTitle:@"Open System Settings"];
    [alert addButtonWithTitle:@"Later"];

    NSModalResponse response = [alert runModal];
    if (response == NSAlertFirstButtonReturn) {
        [self openAccessibilitySettings:nil];
    }
}

- (void)openAccessibilitySettings:(id)sender
{
    (void)sender;
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
    [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)checkPermissionAgain:(id)sender
{
    (void)sender;
    if (![self isAccessibilityTrustedWithPrompt:NO]) {
        [self updateStatusTitle:@"Command Kana: Permission Required"];
        [self showAccessibilityPermissionAlert];
        return;
    }

    [self startEventTap];
}

- (void)quit:(id)sender
{
    (void)sender;
    [NSApp terminate:self];
}


@end
