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

#import "HorosUITheme.h"
#import "HorosLucideIcons.h"
#import "HorosModernControls.h"
#import "HorosModernToolbar.h"
#import <objc/runtime.h>

NSString * const HorosUIAppearanceModeDefaultsKey = @"HorosUIAppearanceMode";
NSString * const HorosUIUseLegacyToolbarIconsDefaultsKey = @"HorosUIUseLegacyToolbarIcons";
NSString * const HorosUIThemeDidChangeNotification = @"HorosUIThemeDidChangeNotification";

const CGFloat HorosUICornerRadius = 2.0;
const CGFloat HorosUISharpCornerRadius = 0.0;

static char kHorosWindowStyledKey;
static char kHorosViewStyledKey;
static char kHorosButtonFrameAdjustedKey;
static char kHorosToolbarItemOriginalImageKey;

static BOOL HorosIsSpecialOverlayWindow(NSWindow *window)
{
    if (!window) return YES;
    NSString *className = NSStringFromClass([window class]);
    if ([className isEqualToString:@"LoupeWindow"] ||
        [className isEqualToString:@"NSFullScreenWindow"] ||
        [className isEqualToString:@"NSPopoverFrame"] ||
        [className hasPrefix:@"_NS"] ||
        [className hasPrefix:@"NSStatusBar"]) {
        return YES;
    }
    return NO;
}

static BOOL HorosShouldSkipViewSubtree(NSView *view)
{
    if (!view) return YES;
    if ([view isKindOfClass:[NSOpenGLView class]]) return YES;
    NSString *className = NSStringFromClass([view class]);
    if ([className isEqualToString:@"DCMView"] ||
        [className isEqualToString:@"MPRDCMView"] ||
        [className isEqualToString:@"VRView"] ||
        [className isEqualToString:@"SRView"] ||
        [className isEqualToString:@"LoupeView"] ||
        [className isEqualToString:@"PreviewView"] ||
        [className isEqualToString:@"CLUTOpacityView"] ||
        [className isEqualToString:@"ColorTransferView"] ||
        [className isEqualToString:@"OpacityTransferView"] ||
        [className isEqualToString:@"HistoView"] ||
        [className isEqualToString:@"WebView"] ||
        [className isEqualToString:@"WKWebView"] ||
        [className isEqualToString:@"HorosModernToolbarView"] ||
        [className isEqualToString:@"HorosToolbarIconButton"] ||
        [className isEqualToString:@"HorosToolbarCustomItemSlot"] ||
        [className containsString:@"NSHostingView"] ||
        [className containsString:@"SwiftUI"]) {
        return YES;
    }
    return NO;
}

static void HorosApplyRoundedRectBorderShapeIfAvailable(id control)
{
#if defined(__MAC_26_0) && __MAC_OS_X_VERSION_MAX_ALLOWED >= __MAC_26_0
    if (@available(macOS 26.0, *)) {
        if ([control respondsToSelector:@selector(setBorderShape:)]) {
            [(NSButton *)control setBorderShape:NSControlBorderShapeRoundedRectangle];
        }
    }
#else
    (void)control;
#endif
}

@interface HorosUITheme ()
@property (nonatomic, assign) BOOL installed;
@property (nonatomic, assign) BOOL appearanceMenuInstalled;
@end

@implementation HorosUITheme

+ (instancetype)sharedTheme
{
    static HorosUITheme *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[HorosUITheme alloc] init];
    });
    return shared;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        [[NSUserDefaults standardUserDefaults] registerDefaults:@{
            HorosUIAppearanceModeDefaultsKey: @(HorosUIAppearanceModeSystem),
            HorosUIUseLegacyToolbarIconsDefaultsKey: @(NO)
        }];
    }
    return self;
}

+ (void)install
{
    HorosUITheme *theme = [self sharedTheme];
    if (theme.installed) {
        return;
    }
    theme.installed = YES;

    [theme applyConfiguredAppearance];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:theme
           selector:@selector(handleWindowNotification:)
               name:NSWindowDidBecomeMainNotification
             object:nil];
    [nc addObserver:theme
           selector:@selector(handleWindowNotification:)
               name:NSWindowDidBecomeKeyNotification
             object:nil];
    [nc addObserver:theme
           selector:@selector(handleWindowDidUpdate:)
               name:NSWindowDidUpdateNotification
             object:nil];
    [nc addObserver:theme
           selector:@selector(handleSheetNotification:)
               name:NSWindowWillBeginSheetNotification
             object:nil];
    [nc addObserver:theme
           selector:@selector(handleToolbarWillAddItem:)
               name:NSToolbarWillAddItemNotification
             object:nil];

    [self refreshAllWindows];
}

#pragma mark - Appearance Mode

- (HorosUIAppearanceMode)appearanceMode
{
    NSInteger raw = [[NSUserDefaults standardUserDefaults] integerForKey:HorosUIAppearanceModeDefaultsKey];
    if (raw < HorosUIAppearanceModeSystem || raw > HorosUIAppearanceModeLight) {
        return HorosUIAppearanceModeSystem;
    }
    return (HorosUIAppearanceMode)raw;
}

- (void)setAppearanceMode:(HorosUIAppearanceMode)appearanceMode
{
    [[NSUserDefaults standardUserDefaults] setInteger:appearanceMode forKey:HorosUIAppearanceModeDefaultsKey];
    [self applyConfiguredAppearance];
    [HorosUITheme refreshAllWindows];
    [[NSNotificationCenter defaultCenter] postNotificationName:HorosUIThemeDidChangeNotification object:self];
}

- (BOOL)useLegacyToolbarIcons
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:HorosUIUseLegacyToolbarIconsDefaultsKey];
}

- (void)setUseLegacyToolbarIcons:(BOOL)useLegacyToolbarIcons
{
    [[NSUserDefaults standardUserDefaults] setBool:useLegacyToolbarIcons forKey:HorosUIUseLegacyToolbarIconsDefaultsKey];
    [HorosUITheme refreshAllToolbarIcons];
    [[NSNotificationCenter defaultCenter] postNotificationName:HorosUIThemeDidChangeNotification object:self];
}

- (void)applyConfiguredAppearance
{
    if (!NSApp) return;
    switch (self.appearanceMode) {
        case HorosUIAppearanceModeDark:
            NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
            break;
        case HorosUIAppearanceModeLight:
            NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
            break;
        case HorosUIAppearanceModeSystem:
        default:
            NSApp.appearance = nil;
            break;
    }
}

#pragma mark - Notifications

- (void)handleWindowNotification:(NSNotification *)note
{
    NSWindow *window = note.object;
    if ([window isKindOfClass:[NSWindow class]]) {
        [HorosUITheme applyToWindow:window];
    }
}

- (void)handleWindowDidUpdate:(NSNotification *)note
{
    NSWindow *window = note.object;
    if ([window isKindOfClass:[NSWindow class]]) {
        if (!objc_getAssociatedObject(window, &kHorosWindowStyledKey)) {
            [HorosUITheme applyToWindow:window];
        } else if (window.toolbar != nil &&
                   window.toolbar.isVisible &&
                   !HorosIsSpecialOverlayWindow(window) &&
                   ![HorosModernToolbarHost hostForWindow:window]) {
            [HorosModernToolbarHost installOnWindow:window];
        }
    }
}

- (void)handleSheetNotification:(NSNotification *)note
{
    NSWindow *parent = note.object;
    if ([parent isKindOfClass:[NSWindow class]]) {
        NSWindow *sheet = parent.attachedSheet;
        if (sheet) {
            [HorosUITheme applyToWindow:sheet];
        }
    }
}

- (void)handleToolbarWillAddItem:(NSNotification *)note
{
    NSToolbarItem *item = note.userInfo[@"item"];
    if ([item isKindOfClass:[NSToolbarItem class]]) {
        [HorosUITheme styleToolbarItem:item];
    }
}

#pragma mark - Window & View Hierarchy Styling

+ (void)refreshAllWindows
{
    for (NSWindow *window in [NSApp windows]) {
        objc_setAssociatedObject(window, &kHorosWindowStyledKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self applyToWindow:window];
    }
}

+ (void)refreshAllToolbarIcons
{
    BOOL useLegacy = [[self sharedTheme] useLegacyToolbarIcons];
    for (NSWindow *window in [NSApp windows]) {
        NSToolbar *toolbar = window.toolbar;
        if (!toolbar) continue;
        for (NSToolbarItem *item in toolbar.items) {
            [self styleToolbarItem:item];
        }
    }
    [HorosModernToolbarHost refreshAllHostsWithLegacyIcons:useLegacy];
}

+ (void)applyToWindow:(NSWindow *)window
{
    if (!window || HorosIsSpecialOverlayWindow(window)) {
        return;
    }

    objc_setAssociatedObject(window, &kHorosWindowStyledKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    // Strip deprecated brushed-metal textured background mask across all windows.
    if ((window.styleMask & NSWindowStyleMaskTexturedBackground) != 0) {
        window.styleMask &= ~NSWindowStyleMaskTexturedBackground;
    }

    // Replace macOS 27's Liquid Glass rounded-capsule NSToolbar visually with our flat,
    // zero-background HorosModernToolbarHost (backed by window.toolbar for full delegate,
    // customization, and plugin compatibility).
    if (window.toolbar != nil) {
        for (NSToolbarItem *item in window.toolbar.items) {
            [self styleToolbarItem:item];
        }
        [HorosModernToolbarHost installOnWindow:window];
    } else if ((window.styleMask & NSWindowStyleMaskTitled) != 0 &&
               ![window isKindOfClass:[NSPanel class]]) {
        window.titlebarSeparatorStyle = NSTitlebarSeparatorStyleLine;
    }

    if (window.contentView) {
        [self applyToViewHierarchy:window.contentView];
    }
}

+ (void)applyToViewHierarchy:(NSView *)rootView
{
    if (!rootView || HorosShouldSkipViewSubtree(rootView)) {
        return;
    }

    [self styleSingleView:rootView];

    // Copy subviews array to remain safe if AppKit mutates layout subviews lazily.
    NSArray<NSView *> *subviews = [[rootView.subviews copy] autorelease];
    for (NSView *subview in subviews) {
        [self applyToViewHierarchy:subview];
    }
}

+ (void)styleSingleView:(NSView *)view
{
    if ([view isKindOfClass:[NSPopUpButton class]]) {
        [self stylePopUpButton:(NSPopUpButton *)view];
    } else if ([view isKindOfClass:[NSButton class]]) {
        [self styleButton:(NSButton *)view];
    } else if ([view isKindOfClass:[NSSegmentedControl class]]) {
        [self styleSegmentedControl:(NSSegmentedControl *)view];
    } else if ([view isKindOfClass:[NSSearchField class]]) {
        [self styleSearchField:(NSSearchField *)view];
    } else if ([view isKindOfClass:[NSComboBox class]]) {
        [self styleComboBox:(NSComboBox *)view];
    } else if ([view isKindOfClass:[NSTextField class]]) {
        [self styleTextField:(NSTextField *)view];
    } else if ([view isKindOfClass:[NSBox class]]) {
        [self styleBox:(NSBox *)view];
    } else if ([view isKindOfClass:[NSTableView class]]) {
        [self styleTableView:(NSTableView *)view];
    } else if ([view isKindOfClass:[NSSplitView class]]) {
        [self styleSplitView:(NSSplitView *)view];
    } else if ([view isKindOfClass:[NSScrollView class]]) {
        [self styleScrollView:(NSScrollView *)view];
    }

    objc_setAssociatedObject(view, &kHorosViewStyledKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

+ (void)styleButton:(NSButton *)button
{
    if (!button.isBordered) {
        return;
    }

    // Never alter checkboxes, radio buttons, disclosure triangles, or circular/help buttons.
    NSCell *cell = button.cell;
    if ([cell isKindOfClass:[NSButtonCell class]]) {
        NSString *role = [cell accessibilityRole];
        if ([role isEqualToString:NSAccessibilityCheckBoxRole] ||
            [role isEqualToString:NSAccessibilityRadioButtonRole]) {
            return;
        }
    }

    NSBezelStyle bezel = button.bezelStyle;
    if (bezel == NSBezelStyleDisclosure ||
        bezel == NSBezelStylePushDisclosure ||
        bezel == NSBezelStyleHelpButton ||
        bezel == NSBezelStyleCircular) {
        return;
    }

    BOOL wasStandardPush = (bezel == NSBezelStylePush);

    // Replace pill/capsule/rounded/textured bezels with sharp minimal-radius SmallSquare bezel.
    if (bezel != NSBezelStyleSmallSquare) {
        button.bezelStyle = NSBezelStyleSmallSquare;
    }
    HorosApplyRoundedRectBorderShapeIfAvailable(button);

    // Standard IB push buttons include extra vertical shadow padding (e.g. 32pt for a 21pt bezel).
    // Inset once when converting to SmallSquare so controls align cleanly without appearing oversized.
    if (wasStandardPush &&
        button.translatesAutoresizingMaskIntoConstraints &&
        !objc_getAssociatedObject(button, &kHorosButtonFrameAdjustedKey)) {
        NSRect frame = button.frame;
        NSControlSize controlSize = button.controlSize;
        if (controlSize == NSControlSizeRegular && frame.size.height >= 29.0 && frame.size.height <= 34.0) {
            CGFloat targetHeight = 24.0;
            CGFloat dy = floor((frame.size.height - targetHeight) * 0.5);
            CGFloat dx = (frame.size.width > 24.0) ? 4.0 : 0.0;
            button.frame = NSMakeRect(frame.origin.x + dx,
                                      frame.origin.y + dy,
                                      frame.size.width - dx * 2.0,
                                      targetHeight);
            objc_setAssociatedObject(button, &kHorosButtonFrameAdjustedKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (controlSize == NSControlSizeSmall && frame.size.height >= 26.0 && frame.size.height <= 30.0) {
            CGFloat targetHeight = 20.0;
            CGFloat dy = floor((frame.size.height - targetHeight) * 0.5);
            CGFloat dx = (frame.size.width > 20.0) ? 3.0 : 0.0;
            button.frame = NSMakeRect(frame.origin.x + dx,
                                      frame.origin.y + dy,
                                      frame.size.width - dx * 2.0,
                                      targetHeight);
            objc_setAssociatedObject(button, &kHorosButtonFrameAdjustedKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }

    // Highlight primary/default action buttons subtly with the system accent tint.
    if ([button.keyEquivalent isEqualToString:@"\r"]) {
        button.contentTintColor = [NSColor controlAccentColor];
    }
}

+ (void)stylePopUpButton:(NSPopUpButton *)popUp
{
    if (!popUp.isBordered) {
        return;
    }

    if (popUp.bezelStyle != NSBezelStyleSmallSquare) {
        popUp.bezelStyle = NSBezelStyleSmallSquare;
    }
    // SmallSquare popups draw the chevron centered over centered text if arrowPosition is
    // NSPopUpArrowAtCenter; keep text left-aligned and place the chevron cleanly at the edge.
    popUp.alignment = NSTextAlignmentLeft;
    if ([popUp.cell isKindOfClass:[NSPopUpButtonCell class]]) {
        NSPopUpButtonCell *cell = (NSPopUpButtonCell *)popUp.cell;
        if (cell.arrowPosition == NSPopUpArrowAtCenter) {
            cell.arrowPosition = NSPopUpArrowAtBottom;
        }
    }
    HorosApplyRoundedRectBorderShapeIfAvailable(popUp);
}

+ (void)styleSegmentedControl:(NSSegmentedControl *)segmented
{
    if (segmented.segmentStyle != NSSegmentStyleSmallSquare) {
        segmented.segmentStyle = NSSegmentStyleSmallSquare;
    }
    HorosApplyRoundedRectBorderShapeIfAvailable(segmented);
}

+ (void)styleSearchField:(NSSearchField *)searchField
{
    // Eliminate pill/capsule round bezel in favor of clean square minimal-radius search field.
    if (searchField.bezelStyle != NSTextFieldSquareBezel) {
        searchField.bezelStyle = NSTextFieldSquareBezel;
    }
    HorosApplyRoundedRectBorderShapeIfAvailable(searchField);
    searchField.wantsLayer = YES;
    searchField.layer.cornerRadius = HorosUICornerRadius;
    searchField.layer.masksToBounds = YES;
}

+ (void)styleComboBox:(NSComboBox *)comboBox
{
    if (comboBox.bezelStyle != NSTextFieldSquareBezel) {
        comboBox.bezelStyle = NSTextFieldSquareBezel;
    }
    HorosApplyRoundedRectBorderShapeIfAvailable(comboBox);
}

+ (void)styleTextField:(NSTextField *)textField
{
    // Leave static labels untouched; only sharpen bordered/bezeled inputs.
    if (!textField.isBezeled && !textField.isBordered) {
        return;
    }
    if (textField.bezelStyle != NSTextFieldSquareBezel) {
        textField.bezelStyle = NSTextFieldSquareBezel;
    }
    HorosApplyRoundedRectBorderShapeIfAvailable(textField);
}

+ (void)styleBox:(NSBox *)box
{
    if (box.boxType == NSBoxSeparator) {
        return;
    }

    // Preserve custom subclasses (e.g. DarkBox, N2AdaptiveBox) while still tightening corners.
    if ([box class] != [NSBox class]) {
        if (box.cornerRadius > HorosUICornerRadius) {
            box.cornerRadius = HorosUICornerRadius;
        }
        return;
    }

    if (box.boxType != NSBoxCustom) {
        box.boxType = NSBoxCustom;
        box.borderType = NSLineBorder;
        box.borderWidth = 1.0;
        box.borderColor = [NSColor separatorColor];
        box.fillColor = [[NSColor controlBackgroundColor] colorWithAlphaComponent:0.45];
    }
    box.cornerRadius = HorosUICornerRadius;
}

+ (void)styleTableView:(NSTableView *)tableView
{
    // Replace deprecated source-list / floating inset rounded selection pills
    // with clean sharp edge-to-edge full-width rows.
    if (tableView.style == NSTableViewStyleAutomatic ||
        tableView.style == NSTableViewStyleInset ||
        tableView.style == NSTableViewStyleSourceList) {
        tableView.style = NSTableViewStyleFullWidth;
    }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if (tableView.selectionHighlightStyle == NSTableViewSelectionHighlightStyleSourceList) {
        tableView.selectionHighlightStyle = NSTableViewSelectionHighlightStyleRegular;
    }
#pragma clang diagnostic pop

    tableView.gridColor = [NSColor separatorColor];
}

+ (void)styleSplitView:(NSSplitView *)splitView
{
    if (splitView.dividerStyle != NSSplitViewDividerStyleThin) {
        splitView.dividerStyle = NSSplitViewDividerStyleThin;
    }
}

+ (void)styleScrollView:(NSScrollView *)scrollView
{
    // Flatten chunky bezel scroll borders into crisp 1px line borders.
    if (scrollView.borderType == NSBezelBorder || scrollView.borderType == NSGrooveBorder) {
        scrollView.borderType = NSLineBorder;
    }
}

#pragma mark - Toolbar Modernization & SF Symbols

+ (nullable NSImage *)symbolImageNamed:(NSString *)symbolName pointSize:(CGFloat)pointSize weight:(NSFontWeight)weight
{
    if (symbolName.length == 0) return nil;
    NSImage *image = [NSImage imageWithSystemSymbolName:symbolName accessibilityDescription:nil];
    if (!image) return nil;

    NSImageSymbolConfiguration *config =
        [NSImageSymbolConfiguration configurationWithPointSize:pointSize
                                                        weight:weight
                                                         scale:NSImageSymbolScaleMedium];
    NSImage *configured = [image imageWithSymbolConfiguration:config];
    NSImage *result = configured ?: image;
    [result setTemplate:YES];
    return result;
}

+ (NSDictionary<NSString *, NSString *> *)toolbarSymbolMap
{
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = [@{
            // Database Browser toolbar items
            @"Import.pdf": @"square.and.arrow.down",
            @"Export.pdf": @"square.and.arrow.up",
            @"Export.icns": @"square.and.arrow.up",
            @"QTExport.pdf": @"film",
            @"Mail.icns": @"envelope",
            @"QueryRetrieve.pdf": @"magnifyingglass.circle",
            @"Send.pdf": @"paperplane",
            @"Send.icns": @"paperplane",
            @"Anonymizer.pdf": @"person.crop.circle.badge.xmark",
            @"Burner.icns": @"opticaldisc",
            @"XML.icns": @"chevron.left.forwardslash.chevron.right",
            @"trash.icns": @"trash",
            @"windows.tif": @"square.grid.2x2",
            @"Viewer.pdf": @"eye",
            @"Movie.pdf": @"play.rectangle",
            @"Report.icns": @"doc.text",
            @"ROIsAndKeys.tif": @"star.square.on.square",
            @"Keys.tif": @"star",
            @"ROIs.tif": @"ruler",
            @"ExportROIAndKeyImages.tif": @"square.and.arrow.up.on.square",
            @"StartupDisk.tif": @"sidebar.left",
            @"Reset.pdf": @"arrow.counterclockwise",
            @"Safari.tif": @"bell",
            @"NSUserAccounts": @"person.2",
            @"O2HMigrationAssistant.png": @"arrow.left.arrow.right.square",

            // 2D / 3D Viewer toolbar items & dynamic icon states
            @"DatabaseWindow.icns": @"tray.full",
            @"Sync.pdf": @"link",
            @"SyncLock.pdf": @"lock.fill",
            @"Revert.tif": @"arrow.uturn.backward",
            @"FlipVertical.pdf": @"arrow.up.and.down.righttriangle.up.righttriangle.down",
            @"FlipHorizontal.pdf": @"arrow.left.and.right.righttriangle.left.righttriangle.right",
            @"FlipData.tif": @"arrow.triangle.2.circlepath",
            @"ROIManager.pdf": @"list.bullet.rectangle",
            @"Print.tiff": @"printer",
            @"BestRendering.pdf": @"sparkles",
            @"Cropping.pdf": @"crop",
            @"MIP.tif": @"cube.transparent",
            @"3DPresetsPanel.tif": @"slider.horizontal.3",
            @"SetPixelValue.pdf": @"wand.and.rays",
            @"Play": @"play.fill",
            @"Pause": @"pause.fill"
        } retain];
    });
    return map;
}

+ (nullable NSImage *)modernSymbolForIdentifierOrName:(nullable NSString *)name
{
    if (name.length == 0) return nil;
    if ([[self sharedTheme] useLegacyToolbarIcons]) {
        return nil;
    }

    // Prefer authentic Lucide vector icons first
    NSImage *lucide = [HorosLucideIcons iconForHorosIdentifier:name size:18.0];
    if (lucide) {
        return lucide;
    }

    NSString *symbolName = [[self toolbarSymbolMap] objectForKey:name];
    if (!symbolName) {
        return nil;
    }
    return [self symbolImageNamed:symbolName pointSize:16.0 weight:NSFontWeightRegular];
}

+ (void)styleToolbarItem:(NSToolbarItem *)item
{
    if (!item) return;

    // Style custom views inside toolbar items with our flat, borderless modern controls.
    if (item.view != nil) {
        [HorosModernControls modernizeToolbarCustomView:item.view forIdentifier:item.itemIdentifier];
        NSSize viewSize = item.view.frame.size;
        if (viewSize.width >= 12.0 && viewSize.height >= 12.0) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            item.minSize = viewSize;
            item.maxSize = NSMakeSize(MAX(item.maxSize.width, viewSize.width),
                                      MAX(item.maxSize.height, viewSize.height));
#pragma clang diagnostic pop
        }
        return;
    }

    // Preserve the original non-symbol image so toggling back to classic icons works live.
    NSImage *originalImage = objc_getAssociatedObject(item, &kHorosToolbarItemOriginalImageKey);
    if (!originalImage && item.image && !item.image.isTemplate) {
        objc_setAssociatedObject(item, &kHorosToolbarItemOriginalImageKey, item.image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        originalImage = item.image;
    }

    if ([[self sharedTheme] useLegacyToolbarIcons]) {
        if (!originalImage) {
            NSImage *named = [NSImage imageNamed:item.itemIdentifier];
            if (named) {
                NSSize s = named.size;
                CGFloat maxSide = MAX(s.width, s.height);
                if (isfinite(maxSide) && maxSide > 36.0) {
                    NSImage *scaled = [[named copy] autorelease];
                    scaled.size = NSMakeSize(MAX(round(32.0 * s.width / maxSide), 1.0),
                                             MAX(round(32.0 * s.height / maxSide), 1.0));
                    originalImage = scaled;
                } else {
                    originalImage = named;
                }
            }
        }
        if (originalImage) {
            item.image = originalImage;
        }
        return;
    }

    NSImage *modernImage = [self modernSymbolForIdentifierOrName:item.itemIdentifier];
    if (!modernImage && originalImage.name.length > 0) {
        modernImage = [self modernSymbolForIdentifierOrName:originalImage.name];
    }

    if (modernImage) {
        item.image = modernImage;
    }
}

#pragma mark - View > Appearance Menu

+ (void)installAppearanceMenuInMainMenu
{
    HorosUITheme *theme = [self sharedTheme];
    if (theme.appearanceMenuInstalled) {
        return;
    }

    NSMenu *mainMenu = NSApp.mainMenu;
    if (!mainMenu) {
        return;
    }

    // Locate the View menu (localized or English "View"), falling back to Window menu.
    NSMenuItem *targetTopItem = nil;
    for (NSMenuItem *item in mainMenu.itemArray) {
        NSString *title = item.title;
        if ([title isEqualToString:NSLocalizedString(@"View", nil)] ||
            [title isEqualToString:@"View"] ||
            [title isEqualToString:@"2D Viewer"]) {
            targetTopItem = item;
            if ([title isEqualToString:@"View"] || [title isEqualToString:NSLocalizedString(@"View", nil)]) {
                break;
            }
        }
    }
    if (!targetTopItem && mainMenu.numberOfItems > 3) {
        targetTopItem = [mainMenu itemAtIndex:3];
    }
    if (!targetTopItem.submenu) {
        return;
    }

    NSMenu *parentMenu = targetTopItem.submenu;
    [parentMenu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *appearanceItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Appearance", nil)
                                                             action:nil
                                                      keyEquivalent:@""] autorelease];
    NSMenu *submenu = [[[NSMenu alloc] initWithTitle:NSLocalizedString(@"Appearance", nil)] autorelease];

    NSMenuItem *systemItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"System Default", nil)
                                                         action:@selector(selectAppearanceMode:)
                                                  keyEquivalent:@""] autorelease];
    systemItem.target = theme;
    systemItem.tag = HorosUIAppearanceModeSystem;
    [submenu addItem:systemItem];

    NSMenuItem *darkItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Dark Workstation", nil)
                                                       action:@selector(selectAppearanceMode:)
                                                keyEquivalent:@""] autorelease];
    darkItem.target = theme;
    darkItem.tag = HorosUIAppearanceModeDark;
    [submenu addItem:darkItem];

    NSMenuItem *lightItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Light Clinical", nil)
                                                        action:@selector(selectAppearanceMode:)
                                                 keyEquivalent:@""] autorelease];
    lightItem.target = theme;
    lightItem.tag = HorosUIAppearanceModeLight;
    [submenu addItem:lightItem];

    [submenu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *modernIconsItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Modern Lucide Icons", nil)
                                                              action:@selector(toggleModernToolbarIcons:)
                                                       keyEquivalent:@""] autorelease];
    modernIconsItem.target = theme;
    [submenu addItem:modernIconsItem];

    appearanceItem.submenu = submenu;
    [parentMenu addItem:appearanceItem];

    theme.appearanceMenuInstalled = YES;
}

- (void)selectAppearanceMode:(NSMenuItem *)sender
{
    self.appearanceMode = (HorosUIAppearanceMode)sender.tag;
}

- (void)toggleModernToolbarIcons:(id)sender
{
    self.useLegacyToolbarIcons = !self.useLegacyToolbarIcons;
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem
{
    if (menuItem.action == @selector(selectAppearanceMode:)) {
        menuItem.state = (self.appearanceMode == (HorosUIAppearanceMode)menuItem.tag) ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (menuItem.action == @selector(toggleModernToolbarIcons:)) {
        menuItem.state = self.useLegacyToolbarIcons ? NSControlStateValueOff : NSControlStateValueOn;
        return YES;
    }
    return YES;
}

@end
