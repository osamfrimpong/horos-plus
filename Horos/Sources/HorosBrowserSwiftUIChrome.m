/*=========================================================================
 This file is part of the Horos Project (www.horosproject.org)

 Horos is free software: you can redistribute it and/or modify
 it under the terms of the GNU Lesser General Public License as published by
 the Free Software Foundation, version 3 of the License.

 Horos is distributed in the hope that it will be useful, but
 WITHOUT ANY WARRANTY EXPRESS OR IMPLIED, INCLUDING ANY WARRANTY OF
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE OR USE. See the
 GNU Lesser General Public License for more details.

 You should have received a copy of the GNU Lesser General Public License
 along with Horos. If not, see http://www.gnu.org/licenses/lgpl.html
 ============================================================================*/

#import "HorosBrowserSwiftUIChrome.h"
#import "BrowserController.h"
#import "HorosQuickOpenAndExport.h"
#import "HorosDicomWebWindowController.h"
#import "PreferencesWindowController.h"
#import "Horos-Swift.h"
#import <objc/runtime.h>

static char kHorosBrowserSwiftUIChromeKey;

@interface HorosBrowserSwiftUIChrome ()
@property (nonatomic, assign, nullable) BrowserController *browser;
@property (nonatomic, retain, nullable) HorosBrowserFilterBarBridge *bridge;
@property (nonatomic, retain, nullable) NSTitlebarAccessoryViewController *accessoryController;
@property (nonatomic, retain, nullable) NSString *retainedModality;
@end

@implementation HorosBrowserSwiftUIChrome

+ (void)installOnBrowser:(BrowserController *)browser
{
    if (!browser || !browser.window) return;
    if (objc_getAssociatedObject(browser.window, &kHorosBrowserSwiftUIChromeKey)) {
        return;
    }

    HorosBrowserSwiftUIChrome *chrome = [[[HorosBrowserSwiftUIChrome alloc] initWithBrowser:browser] autorelease];
    objc_setAssociatedObject(browser.window, &kHorosBrowserSwiftUIChromeKey, chrome, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (instancetype)initWithBrowser:(BrowserController *)browser
{
    self = [super init];
    if (self) {
        _browser = browser;
        _bridge = [[HorosBrowserFilterBarBridge alloc] init];

        __weak HorosBrowserSwiftUIChrome *weakSelf = self;
        _bridge.onSearchChanged = ^(NSString *text) {
            [weakSelf applySearchText:text];
        };
        _bridge.onModalityChanged = ^(NSString *modality) {
            [weakSelf applyModality:modality];
        };
        _bridge.onTimeIntervalChanged = ^(NSInteger intervalType) {
            [weakSelf applyTimeInterval:(int)intervalType];
        };
        _bridge.onQuickOpen = ^{
            [HorosQuickOpenAndExport presentViewWithoutImportingPanelFromWindow:weakSelf.browser.window];
        };
        _bridge.onOpenDicomWeb = ^{
            [[HorosDicomWebWindowController sharedController] showDicomWebBrowser:nil];
        };
        _bridge.onOpenSettings = ^{
            [[PreferencesWindowController sharedPreferencesWindowController] showWindow:nil];
        };

        NSWindow *win = browser.window;
        NSView *barView = _bridge.view;
        barView.frame = NSMakeRect(0.0, 0.0, MAX(NSWidth(win.frame), 640.0), 38.0);
        barView.autoresizingMask = NSViewWidthSizable;

        NSTitlebarAccessoryViewController *vc = [[[NSTitlebarAccessoryViewController alloc] init] autorelease];
        vc.view = barView;
        vc.layoutAttribute = NSLayoutAttributeBottom;
        vc.fullScreenMinHeight = 38.0;

        self.accessoryController = vc;
        [win addTitlebarAccessoryViewController:vc];

        [self syncFromBrowser];
    }
    return self;
}

- (void)dealloc
{
    _bridge.onSearchChanged = nil;
    _bridge.onModalityChanged = nil;
    _bridge.onTimeIntervalChanged = nil;
    _bridge.onQuickOpen = nil;
    _bridge.onOpenDicomWeb = nil;
    _bridge.onOpenSettings = nil;
    [_bridge release];
    [_accessoryController release];
    [_retainedModality release];
    [super dealloc];
}

- (void)syncFromBrowser
{
    if (!_browser || !_bridge) return;
    NSString *search = _browser.searchString ?: @"";
    NSString *mod = _browser.modalityFilter ?: @"All";
    if ([mod rangeOfString:@"All" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        mod = @"All";
    }
    NSString *desc = _browser.filterPredicateDescription ?: @"";
    [_bridge syncWithSearchText:search
                       modality:mod
               timeIntervalType:_browser.timeIntervalType
                  statusSummary:desc];
}

- (void)applySearchText:(NSString *)text
{
    if (!_browser) return;
    [_browser setSearchString:(text ?: @"")];
}

- (void)applyModality:(NSString *)modality
{
    if (!_browser) return;
    if (!modality.length || [modality isEqualToString:@"All"]) {
        self.retainedModality = nil;
        [_browser setModalityFilter:nil];
    } else {
        // BrowserController.setModalityFilter assigns without retaining; keep a retained copy alive.
        self.retainedModality = [[modality copy] autorelease];
        [_browser setModalityFilter:self.retainedModality];
    }
}

- (void)applyTimeInterval:(int)intervalType
{
    if (!_browser) return;
    [_browser setTimeIntervalType:intervalType];
}

@end
