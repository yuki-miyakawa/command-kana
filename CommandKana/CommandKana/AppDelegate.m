//
//  AppDelegate.m
//  CommandKana
//
//  Created by yuki on 2026/05/29.
//

#import "AppDelegate.h"

#import <ApplicationServices/ApplicationServices.h>

#import "CKEventTapController.h"
#import "CKInputSourceSwitcher.h"
#import "CKLogger.h"
#import "CKSettings.h"

@interface AppDelegate ()

@property (nonatomic, strong) CKSettings *settings;
@property (nonatomic, strong) CKInputSourceSwitcher *inputSourceSwitcher;
@property (nonatomic, strong) CKEventTapController *eventTapController;
@property (nonatomic, strong) NSStatusItem *statusItem;
@property (nonatomic, strong) NSMenuItem *statusMenuItem;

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

    if (![self isAccessibilityTrustedWithPrompt:YES]) {
        [self updateStatusTitle:@"Command Kana: Permission Required"];
        [self showAccessibilityPermissionAlert];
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
    self.statusItem.button.title = @"CmdKana";

    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Command Kana"];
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
    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"Quit"
                                                      action:@selector(quit:)
                                               keyEquivalent:@"q"];
    quitItem.target = self;
    [menu addItem:quitItem];

    self.statusItem.menu = menu;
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
