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

#import "HorosModernToolbar.h"
#import "HorosModernControls.h"
#import "HorosLucideIcons.h"
#import "HorosUITheme.h"
#import "Horos-Swift.h"
#import <objc/runtime.h>

static char kHorosModernToolbarHostKey;
static char kHorosToolbarItemObservingContext;

static BOOL HorosIsFloatingToolbarPanel(NSWindow *window)
{
    if (!window) return NO;
    return [NSStringFromClass([window class]) isEqualToString:@"ToolBarNSWindow"];
}

static BOOL HorosIsSeparatorIdentifier(NSToolbarItemIdentifier ident)
{
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [ident isEqualToString:NSToolbarSeparatorItemIdentifier];
#pragma clang diagnostic pop
}

static BOOL HorosIsSpaceIdentifier(NSToolbarItemIdentifier ident)
{
    return [ident isEqualToString:NSToolbarSpaceItemIdentifier] ||
           [ident isEqualToString:NSToolbarFlexibleSpaceItemIdentifier] ||
           HorosIsSeparatorIdentifier(ident);
}

#pragma mark - HorosToolbarCustomItemSlot

/**
 * Transparent, zero-background wrapper around a custom-view NSToolbarItem
 * (such as toolsView, WLWWView, FusionView, orientationView, annotations, etc.)
 * that places its optional micro-label on the exact same baseline as icon buttons.
 */
@interface HorosToolbarCustomItemSlot : NSView
@property (nonatomic, assign, nullable) NSToolbarItem *representedToolbarItem;
@property (nonatomic, assign, nullable) NSView *hostedCustomView;
@property (nonatomic, copy, nullable) NSString *labelText;
@property (nonatomic, assign) BOOL showsLabel;
@property (nonatomic, assign) NSSize customNaturalSize;
- (NSSize)idealSize;
@end

@implementation HorosToolbarCustomItemSlot

- (void)dealloc
{
    [_labelText release];
    [super dealloc];
}

- (BOOL)isFlipped
{
    return YES;
}

- (void)setLabelText:(NSString *)labelText
{
    if (![_labelText isEqualToString:labelText]) {
        [_labelText release];
        _labelText = [labelText copy];
        [self setNeedsDisplay:YES];
    }
}

- (void)setShowsLabel:(BOOL)showsLabel
{
    if (_showsLabel != showsLabel) {
        _showsLabel = showsLabel;
        [self setNeedsLayout:YES];
        [self setNeedsDisplay:YES];
    }
}

- (NSSize)idealSize
{
    CGFloat w = MAX(self.customNaturalSize.width, 32.0);
    if (self.showsLabel && self.labelText.length > 0) {
        NSFont *font = [NSFont systemFontOfSize:9.5 weight:NSFontWeightMedium];
        NSSize ts = [self.labelText sizeWithAttributes:@{ NSFontAttributeName: font }];
        w = MAX(w, ceil(ts.width) + 10.0);
    }
    CGFloat h = self.customNaturalSize.height + (self.showsLabel ? 18.0 : 4.0);
    return NSMakeSize(ceil(w) + 8.0, ceil(h));
}

- (void)layout
{
    [super layout];
    NSView *cv = self.hostedCustomView;
    if (!cv || cv.superview != self) return;

    CGFloat labelBand = self.showsLabel ? 17.0 : 0.0;
    CGFloat availH = MAX(12.0, NSHeight(self.bounds) - labelBand);
    CGFloat cw = MIN(self.customNaturalSize.width, NSWidth(self.bounds));
    CGFloat ch = MIN(self.customNaturalSize.height, availH);
    CGFloat cx = round((NSWidth(self.bounds) - cw) * 0.5);
    CGFloat cy = round((availH - ch) * 0.5);
    cv.frame = NSMakeRect(cx, cy, cw, ch);
}

- (void)drawRect:(NSRect)dirtyRect
{
    // Zero background, zero rounded corners.
    if (!self.showsLabel || self.labelText.length == 0) return;

    NSFont *font = [NSFont systemFontOfSize:9.5 weight:NSFontWeightMedium];
    NSMutableParagraphStyle *para = [[[NSMutableParagraphStyle alloc] init] autorelease];
    para.alignment = NSTextAlignmentCenter;
    para.lineBreakMode = NSLineBreakByTruncatingTail;

    NSDictionary *attrs = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: [NSColor secondaryLabelColor],
        NSParagraphStyleAttributeName: para
    };

    NSRect labelRect = NSMakeRect(1.0, NSHeight(self.bounds) - 14.0, NSWidth(self.bounds) - 2.0, 13.0);
    [self.labelText drawInRect:labelRect withAttributes:attrs];
}

@end

#pragma mark - HorosToolbarSlotEntry

typedef NS_ENUM(NSInteger, HorosToolbarSlotKind) {
    HorosToolbarSlotKindIconButton = 0,
    HorosToolbarSlotKindCustomView = 1,
    HorosToolbarSlotKindSeparator = 2,
    HorosToolbarSlotKindSpace = 3,
    HorosToolbarSlotKindFlexibleSpace = 4,
};

@interface HorosToolbarSlotEntry : NSObject
@property (nonatomic, assign) HorosToolbarSlotKind kind;
@property (nonatomic, retain) NSToolbarItem *item;
@property (nonatomic, retain, nullable) NSView *slotView;
@property (nonatomic, assign) BOOL autoDividerBefore;
@end

@implementation HorosToolbarSlotEntry
- (void)dealloc
{
    [_item release];
    [_slotView release];
    [super dealloc];
}
@end

#pragma mark - HorosModernToolbarView

@interface HorosModernToolbarView ()
@property (nonatomic, retain) NSMutableArray<HorosToolbarSlotEntry *> *entries;
@property (nonatomic, retain) NSMutableArray<HorosToolbarSlotEntry *> *overflowEntries;
@property (nonatomic, retain) NSMutableArray<NSValue *> *dividerXPositions;
@property (nonatomic, retain) HorosToolbarIconButton *overflowButton;
@property (nonatomic, assign) BOOL hasTallCustomItem;
@end

@implementation HorosModernToolbarView

- (instancetype)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self) {
        _entries = [[NSMutableArray alloc] init];
        _overflowEntries = [[NSMutableArray alloc] init];
        _dividerXPositions = [[NSMutableArray alloc] init];
        _showsLabels = YES;
        _useLegacyIcons = NO;
        _topContentInset = 0.0;

        _overflowButton = [[HorosToolbarIconButton alloc] initWithFrame:NSMakeRect(0, 0, 26, 32)];
        _overflowButton.showsLabel = NO;
        _overflowButton.iconPointSize = 15.0;
        _overflowButton.iconImage = [HorosLucideIcons iconNamed:@"chevrons-right" size:15.0 strokeWidth:1.85];
        _overflowButton.toolTip = NSLocalizedString(@"More Toolbar Items", nil);
        _overflowButton.clickTarget = self;
        _overflowButton.clickAction = @selector(showOverflowMenu:);
        _overflowButton.hidden = YES;
        [self addSubview:_overflowButton];
    }
    return self;
}

- (void)dealloc
{
    [self detachCustomItemViews];
    [_entries release];
    [_overflowEntries release];
    [_dividerXPositions release];
    [_overflowButton release];
    [super dealloc];
}

- (BOOL)isFlipped
{
    return YES;
}

- (BOOL)isOpaque
{
    return YES;
}

- (void)detachCustomItemViews
{
    for (HorosToolbarSlotEntry *entry in self.entries) {
        if (entry.kind == HorosToolbarSlotKindCustomView &&
            [entry.slotView isKindOfClass:[HorosToolbarCustomItemSlot class]]) {
            HorosToolbarCustomItemSlot *slot = (HorosToolbarCustomItemSlot *)entry.slotView;
            if (slot.hostedCustomView && slot.hostedCustomView.superview == slot) {
                [slot.hostedCustomView removeFromSuperview];
            }
            slot.hostedCustomView = nil;
        }
        if (entry.slotView.superview == self) {
            [entry.slotView removeFromSuperview];
        }
    }
    [self.entries removeAllObjects];
    [self.overflowEntries removeAllObjects];
    [self.dividerXPositions removeAllObjects];
}

- (void)reloadItems
{
    [self detachCustomItemViews];
    self.hasTallCustomItem = NO;

    NSToolbar *tb = self.backingToolbar;
    if (!tb) {
        [self setNeedsLayout:YES];
        [self setNeedsDisplay:YES];
        return;
    }

    self.showsLabels = (tb.displayMode != NSToolbarDisplayModeIconOnly);

    NSArray<NSToolbarItem *> *items = tb.items;
    BOOL prevWasWideCluster = NO;
    BOOL hasSeenVisibleItem = NO;

    for (NSToolbarItem *item in items) {
        NSToolbarItemIdentifier ident = item.itemIdentifier;

        HorosToolbarSlotEntry *entry = [[[HorosToolbarSlotEntry alloc] init] autorelease];
        entry.item = item;

        if ([ident isEqualToString:NSToolbarFlexibleSpaceItemIdentifier]) {
            entry.kind = HorosToolbarSlotKindFlexibleSpace;
            [self.entries addObject:entry];
            prevWasWideCluster = NO;
            continue;
        }
        if ([ident isEqualToString:NSToolbarSpaceItemIdentifier]) {
            entry.kind = HorosToolbarSlotKindSpace;
            [self.entries addObject:entry];
            prevWasWideCluster = NO;
            continue;
        }
        if (HorosIsSeparatorIdentifier(ident)) {
            entry.kind = HorosToolbarSlotKindSeparator;
            [self.entries addObject:entry];
            prevWasWideCluster = NO;
            continue;
        }

        if (item.view != nil) {
            NSView *cv = item.view;
            [HorosModernControls modernizeToolbarCustomView:cv forIdentifier:ident];

            NSSize natSize = cv.frame.size;
            if (natSize.width < 12.0 || natSize.height < 12.0) {
                NSSize fitting = cv.fittingSize;
                if (fitting.width > natSize.width) natSize.width = fitting.width;
                if (fitting.height > natSize.height) natSize.height = fitting.height;
            }
            if (natSize.height > 32.0) {
                self.hasTallCustomItem = YES;
            }

            // Use frame-based placement inside our slot so legacy XIB custom views never clip
            if (cv.superview) {
                [cv removeFromSuperview];
            }
            cv.translatesAutoresizingMaskIntoConstraints = YES;
            cv.autoresizingMask = NSViewNotSizable;

            HorosToolbarCustomItemSlot *slot = [[[HorosToolbarCustomItemSlot alloc] initWithFrame:NSMakeRect(0, 0, natSize.width + 4.0, natSize.height + 16.0)] autorelease];
            slot.representedToolbarItem = item;
            slot.hostedCustomView = cv;
            slot.customNaturalSize = natSize;
            slot.labelText = item.label;
            slot.showsLabel = self.showsLabels;
            slot.toolTip = [HorosModernControls customViewHasOwnControlTooltips:cv forIdentifier:ident]
                ? nil
                : [HorosModernControls toolTipForToolbarItem:item];
            [slot addSubview:cv];

            BOOL isWideCluster = (natSize.width >= 76.0);
            entry.kind = HorosToolbarSlotKindCustomView;
            entry.slotView = slot;
            // Subtle hairline divider only around multi-control clusters (never isolating single icons)
            if (hasSeenVisibleItem && (isWideCluster || prevWasWideCluster)) {
                entry.autoDividerBefore = YES;
            }
            [self addSubview:slot];
            [self.entries addObject:entry];
            prevWasWideCluster = isWideCluster;
            hasSeenVisibleItem = YES;
        } else {
            HorosToolbarIconButton *btn = [[[HorosToolbarIconButton alloc] initWithFrame:NSMakeRect(0, 0, 48, 46)] autorelease];
            btn.representedToolbarItem = item;
            btn.showsLabel = self.showsLabels;
            btn.labelText = item.label;
            btn.toolTip = [HorosModernControls toolTipForToolbarItem:item];
            btn.enabled = item.isEnabled;
            btn.iconPointSize = 18.0;
            btn.iconImage = [HorosModernControls modernIconForToolbarItem:item
                                                                pointSize:18.0
                                                           useLegacyIcons:self.useLegacyIcons];
            btn.active = (tb.selectedItemIdentifier != nil &&
                          [tb.selectedItemIdentifier isEqualToString:ident]);

            entry.kind = HorosToolbarSlotKindIconButton;
            entry.slotView = btn;
            if (hasSeenVisibleItem && prevWasWideCluster) {
                entry.autoDividerBefore = YES;
            }
            [self addSubview:btn];
            [self.entries addObject:entry];
            prevWasWideCluster = NO;
            hasSeenVisibleItem = YES;
        }
    }

    [self setNeedsLayout:YES];
    [self setNeedsDisplay:YES];
}

- (void)syncItemStates
{
    NSToolbar *tb = self.backingToolbar;
    if (!tb) return;

    NSString *selectedIdent = tb.selectedItemIdentifier;

    for (HorosToolbarSlotEntry *entry in self.entries) {
        NSToolbarItem *item = entry.item;
        if (entry.kind == HorosToolbarSlotKindIconButton &&
            [entry.slotView isKindOfClass:[HorosToolbarIconButton class]]) {
            HorosToolbarIconButton *btn = (HorosToolbarIconButton *)entry.slotView;
            btn.showsLabel = self.showsLabels;
            btn.labelText = item.label;
            btn.toolTip = [HorosModernControls toolTipForToolbarItem:item];
            btn.enabled = item.isEnabled;
            btn.active = (selectedIdent != nil && [selectedIdent isEqualToString:item.itemIdentifier]);
            btn.iconImage = [HorosModernControls modernIconForToolbarItem:item
                                                                pointSize:18.0
                                                           useLegacyIcons:self.useLegacyIcons];
        } else if (entry.kind == HorosToolbarSlotKindCustomView &&
                   [entry.slotView isKindOfClass:[HorosToolbarCustomItemSlot class]]) {
            HorosToolbarCustomItemSlot *slot = (HorosToolbarCustomItemSlot *)entry.slotView;
            slot.showsLabel = self.showsLabels;
            slot.labelText = item.label;
            slot.toolTip = [HorosModernControls customViewHasOwnControlTooltips:slot.hostedCustomView forIdentifier:item.itemIdentifier]
                ? nil
                : [HorosModernControls toolTipForToolbarItem:item];
            [HorosModernControls refreshDynamicTooltipsInCustomView:slot.hostedCustomView forIdentifier:item.itemIdentifier];
        }
    }
    [self setNeedsDisplay:YES];
}

- (CGFloat)preferredBarHeight
{
    if (self.hasTallCustomItem) {
        return self.showsLabels ? 68.0 : 54.0;
    }
    return self.showsLabels ? 54.0 : 40.0;
}

- (void)layout
{
    [super layout];

    [self.overflowEntries removeAllObjects];
    [self.dividerXPositions removeAllObjects];

    NSRect bounds = self.bounds;
    CGFloat topInset = self.topContentInset;
    CGFloat contentH = MAX(24.0, NSHeight(bounds) - topInset - 1.0); // 1px bottom border
    CGFloat padLeft = 14.0;
    CGFloat padRight = 14.0;
    CGFloat itemGap = 12.0;
    CGFloat dividerSpace = 19.0; // 9px + 1px line + 9px
    CGFloat overflowW = 30.0;

    // First pass: measure widths & count flexible spaces
    CGFloat fixedTotal = padLeft + padRight;
    NSInteger flexCount = 0;
    NSUInteger count = self.entries.count;
    CGFloat *widths = count > 0 ? (CGFloat *)calloc(count, sizeof(CGFloat)) : NULL;

    for (NSUInteger i = 0; i < count; i++) {
        HorosToolbarSlotEntry *entry = self.entries[i];
        CGFloat w = 0.0;
        switch (entry.kind) {
            case HorosToolbarSlotKindIconButton: {
                HorosToolbarIconButton *btn = (HorosToolbarIconButton *)entry.slotView;
                w = [btn idealSize].width;
                break;
            }
            case HorosToolbarSlotKindCustomView: {
                HorosToolbarCustomItemSlot *slot = (HorosToolbarCustomItemSlot *)entry.slotView;
                w = [slot idealSize].width;
                break;
            }
            case HorosToolbarSlotKindSeparator:
                w = dividerSpace;
                break;
            case HorosToolbarSlotKindSpace:
                w = 14.0;
                break;
            case HorosToolbarSlotKindFlexibleSpace:
                w = 0.0;
                flexCount++;
                break;
        }
        widths[i] = w;
        if (entry.autoDividerBefore && i > 0) {
            fixedTotal += dividerSpace;
        }
        fixedTotal += w;
        if (i + 1 < count) {
            fixedTotal += itemGap;
        }
    }

    BOOL needsOverflow = (fixedTotal > NSWidth(bounds) + 1.0);
    CGFloat maxX = NSWidth(bounds) - padRight - (needsOverflow ? overflowW : 0.0);
    CGFloat flexExtra = (!needsOverflow && flexCount > 0)
        ? MAX(0.0, (NSWidth(bounds) - fixedTotal) / (CGFloat)flexCount)
        : 0.0;

    // Second pass: place items left-to-right, overflowing cleanly if wider than bounds
    CGFloat cursorX = padLeft;
    BOOL overflowing = NO;

    for (NSUInteger i = 0; i < count; i++) {
        HorosToolbarSlotEntry *entry = self.entries[i];
        CGFloat w = widths[i];

        if (entry.kind == HorosToolbarSlotKindFlexibleSpace) {
            if (!overflowing) {
                cursorX += flexExtra + itemGap;
            }
            continue;
        }
        if (entry.kind == HorosToolbarSlotKindSpace) {
            if (!overflowing) {
                cursorX += w + itemGap;
            }
            continue;
        }
        if (entry.kind == HorosToolbarSlotKindSeparator) {
            if (!overflowing && cursorX + dividerSpace <= maxX) {
                [self.dividerXPositions addObject:@(round(cursorX + dividerSpace * 0.5))];
                cursorX += dividerSpace + itemGap;
            }
            continue;
        }

        CGFloat needed = w + ((entry.autoDividerBefore && cursorX > padLeft + 2.0) ? dividerSpace : 0.0);
        if (overflowing || (cursorX + needed > maxX && cursorX > padLeft + 2.0)) {
            overflowing = YES;
            entry.slotView.hidden = YES;
            [self.overflowEntries addObject:entry];
            continue;
        }

        if (entry.autoDividerBefore && cursorX > padLeft + 2.0) {
            [self.dividerXPositions addObject:@(round(cursorX + dividerSpace * 0.5))];
            cursorX += dividerSpace;
        }

        entry.slotView.hidden = NO;
        CGFloat slotH = contentH - 4.0;
        CGFloat y = topInset + 2.0;
        // Every icon button and custom slot shares the exact same vertical band so icons align on one
        // crisp horizontal midline and micro-labels align on one razor-sharp bottom baseline.
        entry.slotView.frame = NSMakeRect(round(cursorX), y, round(w), round(slotH));
        if (entry.kind == HorosToolbarSlotKindCustomView) {
            [entry.slotView setNeedsLayout:YES];
        }

        cursorX += w + itemGap;
    }

    if (widths) {
        free(widths);
    }

    if (self.overflowEntries.count > 0) {
        self.overflowButton.hidden = NO;
        CGFloat ovH = 32.0;
        self.overflowButton.frame = NSMakeRect(round(NSWidth(bounds) - overflowW - 4.0),
                                               round(topInset + (contentH - ovH) * 0.5),
                                               overflowW,
                                               ovH);
    } else {
        self.overflowButton.hidden = YES;
    }

    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect
{
    NSRect bounds = self.bounds;

    // Clean, flat modern workstation toolbar surface
    [[NSColor windowBackgroundColor] setFill];
    NSRectFill(bounds);

    // Whisper-thin 1px hairline bottom divider separating toolbar from canvas/content
    NSRect bottomSep = NSMakeRect(0.0, NSHeight(bounds) - 1.0, NSWidth(bounds), 1.0);
    [[[NSColor labelColor] colorWithAlphaComponent:0.12] setFill];
    NSRectFillUsingOperation(bottomSep, NSCompositingOperationSourceOver);

    // Subtle 1px vertical dividers between logical control clusters
    CGFloat contentH = MAX(16.0, NSHeight(bounds) - self.topContentInset - 1.0);
    CGFloat divH = MIN(30.0, contentH - 16.0);
    if (divH >= 12.0 && self.dividerXPositions.count > 0) {
        CGFloat divY = round(self.topContentInset + (contentH - divH) * 0.5) - 2.0;
        [[[NSColor labelColor] colorWithAlphaComponent:0.10] setFill];
        for (NSNumber *xNum in self.dividerXPositions) {
            NSRect line = NSMakeRect(xNum.doubleValue, divY, 1.0, divH);
            NSRectFillUsingOperation(line, NSCompositingOperationSourceOver);
        }
    }
}

#pragma mark - Overflow Menu

- (void)showOverflowMenu:(id)sender
{
    if (self.overflowEntries.count == 0) return;

    NSMenu *menu = [[[NSMenu alloc] initWithTitle:NSLocalizedString(@"More", nil)] autorelease];
    menu.autoenablesItems = NO;

    for (HorosToolbarSlotEntry *entry in self.overflowEntries) {
        NSToolbarItem *item = entry.item;
        if (!item) continue;

        if (item.menuFormRepresentation) {
            NSMenuItem *rep = [[item.menuFormRepresentation copy] autorelease];
            if (!rep.image) {
                rep.image = [HorosModernControls modernIconForToolbarItem:item
                                                                pointSize:15.0
                                                           useLegacyIcons:self.useLegacyIcons];
            }
            [menu addItem:rep];
            continue;
        }

        NSMenuItem *mi = [[[NSMenuItem alloc] initWithTitle:(item.label.length > 0 ? item.label : item.itemIdentifier)
                                                     action:@selector(handleOverflowMenuItem:)
                                              keyEquivalent:@""] autorelease];
        mi.target = self;
        mi.representedObject = item;
        mi.enabled = item.isEnabled && (item.action != NULL);
        mi.image = [HorosModernControls modernIconForToolbarItem:item
                                                       pointSize:15.0
                                                  useLegacyIcons:self.useLegacyIcons];
        [menu addItem:mi];
    }

    NSPoint popPt = NSMakePoint(0.0, NSHeight(self.overflowButton.bounds) + 2.0);
    [menu popUpMenuPositioningItem:nil atLocation:popPt inView:self.overflowButton];
}

- (void)handleOverflowMenuItem:(NSMenuItem *)sender
{
    NSToolbarItem *item = sender.representedObject;
    if ([item isKindOfClass:[NSToolbarItem class]] && item.action != NULL) {
        [NSApp sendAction:item.action to:item.target from:item];
    }
}

#pragma mark - Context Menu (Icon & Text / Icon Only / Customize)

- (NSMenu *)menuForEvent:(NSEvent *)event
{
    NSMenu *menu = [[[NSMenu alloc] initWithTitle:NSLocalizedString(@"Toolbar", nil)] autorelease];

    NSMenuItem *iconAndText = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Icon and Text", nil)
                                                          action:@selector(selectIconAndText:)
                                                   keyEquivalent:@""] autorelease];
    iconAndText.target = self;
    iconAndText.state = self.showsLabels ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:iconAndText];

    NSMenuItem *iconOnly = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Icon Only", nil)
                                                       action:@selector(selectIconOnly:)
                                                keyEquivalent:@""] autorelease];
    iconOnly.target = self;
    iconOnly.state = self.showsLabels ? NSControlStateValueOff : NSControlStateValueOn;
    [menu addItem:iconOnly];

    if (self.backingToolbar.allowsUserCustomization) {
        [menu addItem:[NSMenuItem separatorItem]];
        NSMenuItem *customize = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Customize Toolbar…", nil)
                                                            action:@selector(runNativeCustomization:)
                                                     keyEquivalent:@""] autorelease];
        customize.target = self;
        [menu addItem:customize];
    }

    return menu;
}

- (void)selectIconAndText:(id)sender
{
    self.showsLabels = YES;
    self.backingToolbar.displayMode = NSToolbarDisplayModeIconAndLabel;
    [self syncItemStates];
    [self setNeedsLayout:YES];
    [[HorosModernToolbarHost hostForWindow:self.window] updateBarHeight];
}

- (void)selectIconOnly:(id)sender
{
    self.showsLabels = NO;
    self.backingToolbar.displayMode = NSToolbarDisplayModeIconOnly;
    [self syncItemStates];
    [self setNeedsLayout:YES];
    [[HorosModernToolbarHost hostForWindow:self.window] updateBarHeight];
}

- (void)runNativeCustomization:(id)sender
{
    HorosModernToolbarHost *host = [HorosModernToolbarHost hostForWindow:self.window];
    if (host) {
        [host beginCustomizationSheet];
    }
}

@end

#pragma mark - HorosModernToolbarHost

@interface HorosModernToolbarHost ()
@property (nonatomic, assign, nullable) NSWindow *window;
@property (nonatomic, assign, nullable) NSToolbar *backingToolbar;
@property (nonatomic, retain, nullable) HorosSwiftUIToolbarBridge *swiftToolbar;
@property (nonatomic, retain, nullable) NSTitlebarAccessoryViewController *accessoryController;
@property (nonatomic, retain) NSMutableArray<NSToolbarItem *> *observedItems;
@property (nonatomic, assign) BOOL isFloatingPanel;
@property (nonatomic, assign) BOOL inCustomization;
@property (nonatomic, assign) BOOL validationScheduled;
@end

@implementation HorosModernToolbarHost

- (nullable NSView *)toolbarView
{
    return self.swiftToolbar.view;
}

+ (nullable HorosModernToolbarHost *)hostForWindow:(NSWindow *)window
{
    if (!window) return nil;
    return objc_getAssociatedObject(window, &kHorosModernToolbarHostKey);
}

+ (nullable HorosModernToolbarHost *)installOnWindow:(NSWindow *)window
{
    if (!window || !window.toolbar) return nil;

    HorosModernToolbarHost *existing = [self hostForWindow:window];
    if (existing) {
        if (existing.backingToolbar != window.toolbar) {
            [self removeFromWindow:window];
        } else {
            // Re-hide native toolbar if caller explicitly called setVisible:YES after init
            if (!existing.inCustomization && window.toolbar.isVisible) {
                window.toolbar.visible = NO;
            }
            [existing syncTopInsetIfFloating];
            [existing validateAndSyncItems];
            return existing;
        }
    }

    // Respect controllers that intentionally created a hidden toolbar (e.g., borderless VR mode)
    if (!window.toolbar.isVisible) {
        return nil;
    }

    HorosModernToolbarHost *host = [[[HorosModernToolbarHost alloc] initWithWindow:window] autorelease];
    objc_setAssociatedObject(window, &kHorosModernToolbarHostKey, host, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return host;
}

+ (void)removeFromWindow:(NSWindow *)window
{
    if (!window) return;
    HorosModernToolbarHost *host = [self hostForWindow:window];
    if (host) {
        [host teardown];
        objc_setAssociatedObject(window, &kHorosModernToolbarHostKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

+ (void)refreshAllHostsWithLegacyIcons:(BOOL)useLegacy
{
    for (NSWindow *win in [NSApp windows]) {
        HorosModernToolbarHost *host = [self hostForWindow:win];
        if (host) {
            [host refreshAppearanceAndIcons:useLegacy];
        }
    }
}

- (instancetype)initWithWindow:(NSWindow *)window
{
    self = [super init];
    if (self) {
        _window = window;
        _backingToolbar = window.toolbar;
        _observedItems = [[NSMutableArray alloc] init];
        _isFloatingPanel = HorosIsFloatingToolbarPanel(window);

        // Hide macOS 27's native Liquid Glass pill NSToolbar while keeping window.toolbar alive
        // for delegates, plugins, customization, and legacy ToolBarNSWindow.toolbar.delegate callers.
        _backingToolbar.visible = NO;

        HorosSwiftUIToolbarBridge *bridge = [[[HorosSwiftUIToolbarBridge alloc] init] autorelease];
        bridge.backingToolbar = _backingToolbar;
        bridge.useLegacyIcons = [[HorosUITheme sharedTheme] useLegacyToolbarIcons];
        __weak HorosModernToolbarHost *weakSelf = self;
        bridge.onDisplayModeChanged = ^(BOOL showsLabels) {
            (void)showsLabels;
            [weakSelf updateBarHeight];
        };
        bridge.onCustomizeRequested = ^{
            [weakSelf beginCustomizationSheet];
        };
        self.swiftToolbar = bridge;

        [bridge reloadItems];
        [self startObservingToolbarItems];

        if (_isFloatingPanel) {
            [self mountIntoFloatingPanel];
        } else {
            [self mountAsTitlebarAccessory];
        }

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(handleWindowDidUpdate:) name:NSWindowDidUpdateNotification object:window];
        [nc addObserver:self selector:@selector(handleWindowDidResize:) name:NSWindowDidResizeNotification object:window];
        [nc addObserver:self selector:@selector(handleWindowWillClose:) name:NSWindowWillCloseNotification object:window];
        [nc addObserver:self selector:@selector(handleToolbarStructureChanged:) name:NSToolbarWillAddItemNotification object:_backingToolbar];
        [nc addObserver:self selector:@selector(handleToolbarStructureChanged:) name:NSToolbarDidRemoveItemNotification object:_backingToolbar];

        [self validateAndSyncItems];
    }
    return self;
}

- (void)dealloc
{
    [self teardown];
    [_observedItems release];
    [_swiftToolbar release];
    [_accessoryController release];
    [super dealloc];
}

- (void)teardown
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stopObservingToolbarItems];

    if (self.swiftToolbar) {
        self.swiftToolbar.onDisplayModeChanged = nil;
        self.swiftToolbar.onCustomizeRequested = nil;
        [self.swiftToolbar detachCustomItemViews];
        if (self.swiftToolbar.view.superview) {
            [self.swiftToolbar.view removeFromSuperview];
        }
    }

    if (self.accessoryController && self.window) {
        NSUInteger idx = [self.window.titlebarAccessoryViewControllers indexOfObject:self.accessoryController];
        if (idx != NSNotFound) {
            [self.window removeTitlebarAccessoryViewControllerAtIndex:idx];
        }
    }

    self.accessoryController = nil;
    self.window = nil;
    self.backingToolbar = nil;
}

- (void)syncTopInsetIfFloating
{
    if (!self.isFloatingPanel || !self.window || !self.swiftToolbar) return;
    // ToolBarNSWindow shifts its frame upward by statusBarThickness so its titlebar sits behind the menu bar.
    // On notched displays where menu bar height exceeds titlebar height, inset the top cleanly.
    CGFloat frameH = NSHeight(self.window.frame);
    CGFloat contentH = NSHeight(self.window.contentView.bounds);
    CGFloat titlebarH = MAX(0.0, frameH - contentH);
    CGFloat menuBarH = NSStatusBar.systemStatusBar.thickness;
    CGFloat overlap = MAX(0.0, menuBarH - titlebarH);
    if (fabs(self.swiftToolbar.topContentInset - overlap) > 0.5) {
        self.swiftToolbar.topContentInset = overlap;
        [self.swiftToolbar.view setNeedsLayout:YES];
    }
}

- (void)mountIntoFloatingPanel
{
    NSView *contentView = self.window.contentView;
    NSView *barView = self.swiftToolbar.view;
    if (!contentView || !barView) return;

    barView.frame = contentView.bounds;
    barView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [contentView addSubview:barView];
    [self syncTopInsetIfFloating];
}

- (void)mountAsTitlebarAccessory
{
    NSView *barView = self.swiftToolbar.view;
    if (!self.window || !barView) return;

    CGFloat barHeight = [self.swiftToolbar preferredBarHeight];
    barView.frame = NSMakeRect(0.0, 0.0, MAX(NSWidth(self.window.frame), 320.0), barHeight);
    barView.autoresizingMask = NSViewWidthSizable;

    NSTitlebarAccessoryViewController *vc = [[[NSTitlebarAccessoryViewController alloc] init] autorelease];
    vc.view = barView;
    vc.layoutAttribute = NSLayoutAttributeBottom;
    vc.fullScreenMinHeight = barHeight;

    self.accessoryController = vc;
    self.window.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    [self.window addTitlebarAccessoryViewController:vc];
}

- (void)updateBarHeight
{
    NSView *barView = self.swiftToolbar.view;
    if (self.isFloatingPanel || !self.accessoryController || !barView) return;
    CGFloat h = [self.swiftToolbar preferredBarHeight];
    NSRect f = barView.frame;
    if (fabs(f.size.height - h) > 0.5) {
        f.size.height = h;
        barView.frame = f;
        self.accessoryController.fullScreenMinHeight = h;
        [barView setNeedsLayout:YES];
    }
}

#pragma mark - KVO on NSToolbarItem

- (void)startObservingToolbarItems
{
    [self stopObservingToolbarItems];
    if (!self.backingToolbar) return;

    for (NSToolbarItem *item in self.backingToolbar.items) {
        if (HorosIsSpaceIdentifier(item.itemIdentifier)) continue;
        [item addObserver:self forKeyPath:@"image" options:0 context:&kHorosToolbarItemObservingContext];
        [item addObserver:self forKeyPath:@"label" options:0 context:&kHorosToolbarItemObservingContext];
        [item addObserver:self forKeyPath:@"toolTip" options:0 context:&kHorosToolbarItemObservingContext];
        [item addObserver:self forKeyPath:@"enabled" options:0 context:&kHorosToolbarItemObservingContext];
        [self.observedItems addObject:item];
    }
}

- (void)stopObservingToolbarItems
{
    for (NSToolbarItem *item in self.observedItems) {
        @try {
            [item removeObserver:self forKeyPath:@"image" context:&kHorosToolbarItemObservingContext];
            [item removeObserver:self forKeyPath:@"label" context:&kHorosToolbarItemObservingContext];
            [item removeObserver:self forKeyPath:@"toolTip" context:&kHorosToolbarItemObservingContext];
            [item removeObserver:self forKeyPath:@"enabled" context:&kHorosToolbarItemObservingContext];
        } @catch (NSException *exception) {
            (void)exception;
        }
    }
    [self.observedItems removeAllObjects];
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(void *)context
{
    if (context == &kHorosToolbarItemObservingContext) {
        if (!self.inCustomization) {
            [self.swiftToolbar syncItemStates];
        }
        return;
    }
    [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

#pragma mark - Validation & Live Sync

- (void)reloadItems
{
    if (self.inCustomization || !self.backingToolbar) return;
    [self stopObservingToolbarItems];
    [self.swiftToolbar reloadItems];
    [self startObservingToolbarItems];
    [self updateBarHeight];
    [self validateAndSyncItems];
}

- (void)validateAndSyncItems
{
    self.validationScheduled = NO;
    if (self.inCustomization || !self.window) return;

    // If a controller detached window.toolbar (e.g., switching to floating panel), tear down cleanly
    if (self.window.toolbar == nil) {
        NSWindow *w = self.window;
        [HorosModernToolbarHost removeFromWindow:w];
        return;
    }

    // Detect end of native customization palette
    if (self.backingToolbar && self.backingToolbar.isVisible && !self.backingToolbar.customizationPaletteIsRunning) {
        self.backingToolbar.visible = NO;
    }

    // Run standard NSToolbarItem validation so enabled/disabled icons stay accurate
    for (NSToolbarItem *item in self.backingToolbar.items) {
        if (item.view != nil || HorosIsSpaceIdentifier(item.itemIdentifier)) continue;
        if (!item.autovalidates) continue;

        SEL action = item.action;
        if (action == NULL) {
            item.enabled = NO;
            continue;
        }

        id validator = item.target;
        if (!validator) {
            validator = [NSApp targetForAction:action to:nil from:item];
        }
        if (!validator) {
            item.enabled = NO;
        } else if ([validator respondsToSelector:@selector(validateToolbarItem:)]) {
            item.enabled = [(id<NSToolbarItemValidation>)validator validateToolbarItem:item];
        } else if ([validator respondsToSelector:action]) {
            item.enabled = YES;
        } else {
            item.enabled = NO;
        }
    }

    [self.swiftToolbar syncItemStates];
}

- (void)refreshAppearanceAndIcons:(BOOL)useLegacy
{
    self.swiftToolbar.useLegacyIcons = useLegacy;
    for (NSToolbarItem *item in self.backingToolbar.items) {
        if (item.view) {
            [HorosModernControls refreshIconsInCustomView:item.view useLegacyIcons:useLegacy];
        }
    }
    [self.swiftToolbar syncItemStates];
    [self.swiftToolbar.view setNeedsDisplay:YES];
}

#pragma mark - Native Customization Bridge

- (void)beginCustomizationSheet
{
    if (self.inCustomization || !self.backingToolbar || !self.window) return;
    self.inCustomization = YES;

    [self stopObservingToolbarItems];
    [self.swiftToolbar detachCustomItemViews];
    self.swiftToolbar.view.hidden = YES;

    self.backingToolbar.visible = YES;
    [self.backingToolbar runCustomizationPalette:nil];

    // Poll cleanly until the native customization sheet closes, then restore the SwiftUI bar
    [self performSelector:@selector(checkCustomizationFinished) withObject:nil afterDelay:0.25];
}

- (void)checkCustomizationFinished
{
    if (!self.inCustomization || !self.backingToolbar) return;
    if (self.backingToolbar.customizationPaletteIsRunning) {
        [self performSelector:@selector(checkCustomizationFinished) withObject:nil afterDelay:0.25];
        return;
    }

    self.inCustomization = NO;
    self.backingToolbar.visible = NO;
    self.swiftToolbar.view.hidden = NO;
    [self reloadItems];
}

#pragma mark - Notifications

- (void)handleWindowDidUpdate:(NSNotification *)note
{
    if (self.inCustomization) return;
    if (!self.validationScheduled) {
        self.validationScheduled = YES;
        [self performSelector:@selector(validateAndSyncItems) withObject:nil afterDelay:0.06];
    }
}

- (void)handleWindowDidResize:(NSNotification *)note
{
    [self syncTopInsetIfFloating];
    [self.swiftToolbar.view setNeedsLayout:YES];
}

- (void)handleWindowWillClose:(NSNotification *)note
{
    NSWindow *w = self.window;
    [HorosModernToolbarHost removeFromWindow:w];
}

- (void)handleToolbarStructureChanged:(NSNotification *)note
{
    if (self.inCustomization) return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reloadItems) object:nil];
    [self performSelector:@selector(reloadItems) withObject:nil afterDelay:0.02];
}

@end
