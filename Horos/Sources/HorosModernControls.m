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

#import "HorosModernControls.h"
#import "HorosLucideIcons.h"
#import <objc/runtime.h>

static char kHorosOriginalCellImageKey;
static char kHorosOriginalMenuItemImageKey;
static char kHorosOriginalSegmentImageNamesKey;
static char kHorosCustomViewModernizedKey;
static char kHorosCustomViewPolishedSizeKey;

static NSImage *HorosTintedImage(NSImage *image, NSColor *tintColor, NSSize targetSize)
{
    if (!image) return nil;
    if (!image.isTemplate) {
        return image;
    }

    NSColor *drawTint = [[tintColor copy] autorelease];
    NSImage *source = [[image copy] autorelease];
    NSImage *tinted = [NSImage imageWithSize:targetSize flipped:NO drawingHandler:^BOOL(NSRect dstRect) {
        [source drawInRect:dstRect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1.0];
        [drawTint setFill];
        NSRectFillUsingOperation(dstRect, NSCompositingOperationSourceAtop);
        return YES;
    }];
    [tinted setTemplate:NO];
    return tinted;
}

static NSSize HorosAspectFitSize(NSSize src, CGFloat maxSide)
{
    if (src.width <= 0 || src.height <= 0) {
        return NSMakeSize(maxSide, maxSide);
    }
    CGFloat largest = MAX(src.width, src.height);
    if (largest <= maxSide) {
        return src;
    }
    CGFloat scale = maxSide / largest;
    return NSMakeSize(MAX(1.0, round(src.width * scale)), MAX(1.0, round(src.height * scale)));
}

#pragma mark - HorosFlatToolButtonCell

@implementation HorosFlatToolButtonCell

- (instancetype)init
{
    self = [super init];
    if (self) {
        _showsActiveUnderline = YES;
        self.bordered = NO;
        self.imageScaling = NSImageScaleProportionallyDown;
        self.highlightsBy = NSContentsCellMask;
    }
    return self;
}

- (void)drawBezelWithFrame:(NSRect)frame inView:(NSView *)controlView
{
    // Intentionally draw ZERO background and ZERO rounded corners.
}

- (void)drawInteriorWithFrame:(NSRect)cellFrame inView:(NSView *)controlView
{
    NSImage *image = self.image;
    if (!image) {
        [super drawInteriorWithFrame:cellFrame inView:controlView];
        return;
    }

    BOOL isSelected = (self.state == NSControlStateValueOn);
    BOOL isHighlighted = self.isHighlighted;
    BOOL isEnabled = self.isEnabled;

    CGFloat maxIcon = MIN(MIN(NSWidth(cellFrame) - 6.0, NSHeight(cellFrame) - 8.0), 19.0);
    if (maxIcon < 12.0) maxIcon = 12.0;
    NSSize drawSize = HorosAspectFitSize(image.size, maxIcon);

    CGFloat x = round(NSMidX(cellFrame) - drawSize.width * 0.5);
    CGFloat y = round(NSMidY(cellFrame) - drawSize.height * 0.5);
    if (self.showsActiveUnderline) {
        y += controlView.isFlipped ? -1.5 : 1.5;
    }
    NSRect iconRect = NSMakeRect(x, y, drawSize.width, drawSize.height);

    NSColor *tint = nil;
    CGFloat alpha = 1.0;
    if (!isEnabled) {
        tint = [NSColor tertiaryLabelColor];
        alpha = 0.45;
    } else if (isSelected) {
        tint = [NSColor controlAccentColor];
    } else if (isHighlighted) {
        tint = [NSColor labelColor];
        alpha = 0.72;
    } else {
        tint = [[NSColor labelColor] colorWithAlphaComponent:0.80];
    }

    if (image.isTemplate) {
        NSImage *tinted = HorosTintedImage(image, tint, drawSize);
        [tinted drawInRect:iconRect
                  fromRect:NSZeroRect
                 operation:NSCompositingOperationSourceOver
                  fraction:alpha
            respectFlipped:YES
                     hints:nil];
    } else {
        [image drawInRect:iconRect
                 fromRect:NSZeroRect
                operation:NSCompositingOperationSourceOver
                 fraction:isEnabled ? (isHighlighted ? 0.75 : 1.0) : 0.4
           respectFlipped:YES
                    hints:nil];
    }

    // Crisp 2px flat accent underline under the active tool icon (zero box, zero rounded corners)
    if (self.showsActiveUnderline && isSelected && isEnabled) {
        CGFloat barWidth = MIN(NSWidth(cellFrame) - 10.0, 16.0);
        if (barWidth > 4.0) {
            CGFloat barX = round(NSMidX(cellFrame) - barWidth * 0.5);
            CGFloat barY = controlView.isFlipped ? (NSMaxY(cellFrame) - 2.0) : (NSMinY(cellFrame));
            NSRect barRect = NSMakeRect(barX, barY, barWidth, 2.0);
            [[NSColor controlAccentColor] setFill];
            NSRectFill(barRect);
        }
    }
}

@end

#pragma mark - HorosFlatPopUpButtonCell

@implementation HorosFlatPopUpButtonCell

- (void)drawBorderAndBackgroundWithFrame:(NSRect)cellFrame inView:(NSView *)controlView
{
    if (self.iconOnlyMode || self.chevronOnlyMode) {
        // Zero background, zero rounded corners for icon-only & chevron-only popups.
        return;
    }

    // Minimal, crisp flat clinical dropdown: transparent/ultra-subtle hairline bottom border only,
    // zero pill/capsule background, zero rounded corners.
    BOOL highlighted = self.isHighlighted;
    if (highlighted) {
        [[[NSColor labelColor] colorWithAlphaComponent:0.06] setFill];
        NSRectFillUsingOperation(cellFrame, NSCompositingOperationSourceOver);
    }

    CGFloat lineY = controlView.isFlipped ? (NSMaxY(cellFrame) - 1.0) : NSMinY(cellFrame);
    NSRect bottomLine = NSMakeRect(NSMinX(cellFrame), lineY, NSWidth(cellFrame), 1.0);
    [[[NSColor labelColor] colorWithAlphaComponent:self.isEnabled ? 0.16 : 0.08] setFill];
    NSRectFillUsingOperation(bottomLine, NSCompositingOperationSourceOver);
}

- (void)drawTitleWithFrame:(NSRect)cellFrame inView:(NSView *)controlView
{
    if (self.iconOnlyMode || self.chevronOnlyMode) {
        [self drawIconOnlyInFrame:cellFrame inView:controlView];
        return;
    }

    NSString *title = self.titleOfSelectedItem ?: self.title ?: @"";
    NSFont *font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
    NSColor *textColor = self.isEnabled ? [NSColor labelColor] : [NSColor tertiaryLabelColor];

    NSMutableParagraphStyle *para = [[[NSMutableParagraphStyle alloc] init] autorelease];
    para.lineBreakMode = NSLineBreakByTruncatingTail;
    para.alignment = NSTextAlignmentLeft;

    NSDictionary *attrs = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: textColor,
        NSParagraphStyleAttributeName: para
    };

    CGFloat chevronSpace = 16.0;
    CGFloat padLeft = 4.0;
    NSSize textSize = [title sizeWithAttributes:attrs];
    CGFloat textY = round(NSMidY(cellFrame) - textSize.height * 0.5) - 0.5;
    NSRect textRect = NSMakeRect(NSMinX(cellFrame) + padLeft,
                                 textY,
                                 MAX(4.0, NSWidth(cellFrame) - padLeft - chevronSpace),
                                 ceil(textSize.height));
    [title drawInRect:textRect withAttributes:attrs];

    // Draw crisp Lucide chevron-down on the right edge
    NSImage *chevron = [HorosLucideIcons iconNamed:@"chevron-down" size:10.0 strokeWidth:2.0];
    if (chevron) {
        NSColor *chevTint = self.isEnabled ? [NSColor secondaryLabelColor] : [NSColor tertiaryLabelColor];
        NSImage *tinted = HorosTintedImage(chevron, chevTint, NSMakeSize(10.0, 10.0));
        NSRect chevRect = NSMakeRect(NSMaxX(cellFrame) - 13.0,
                                     round(NSMidY(cellFrame) - 5.0),
                                     10.0,
                                     10.0);
        [tinted drawInRect:chevRect
                  fromRect:NSZeroRect
                 operation:NSCompositingOperationSourceOver
                  fraction:1.0
            respectFlipped:YES
                     hints:nil];
    }
}

- (void)drawImageWithFrame:(NSRect)cellFrame inView:(NSView *)controlView
{
    if (self.iconOnlyMode || self.chevronOnlyMode) {
        // Handled in drawTitleWithFrame so icon + micro-chevron compose cleanly without duplication.
        return;
    }
}

- (void)drawIconOnlyInFrame:(NSRect)cellFrame inView:(NSView *)controlView
{
    BOOL isEnabled = self.isEnabled;
    BOOL isHighlighted = self.isHighlighted;
    CGFloat alpha = isEnabled ? (isHighlighted ? 0.65 : 1.0) : 0.4;

    // Pure chevron dropdown trigger (e.g., popupRoi next to toolsMatrix): NEVER show menu item 0's icon
    if (self.chevronOnlyMode) {
        NSImage *chevron = [HorosLucideIcons iconNamed:@"chevron-down" size:12.0 strokeWidth:2.0];
        if (chevron) {
            NSColor *tint = isEnabled ? [NSColor secondaryLabelColor] : [NSColor tertiaryLabelColor];
            NSImage *tintedChev = HorosTintedImage(chevron, tint, NSMakeSize(12.0, 12.0));
            NSRect chevRect = NSMakeRect(round(NSMidX(cellFrame) - 6.0),
                                         round(NSMidY(cellFrame) - 6.0),
                                         12.0,
                                         12.0);
            [tintedChev drawInRect:chevRect
                          fromRect:NSZeroRect
                         operation:NSCompositingOperationSourceOver
                          fraction:alpha
                    respectFlipped:YES
                             hints:nil];
        }
        return;
    }

    NSImage *image = self.image;
    if (!image && self.selectedItem) {
        image = self.selectedItem.image;
    }
    if (!image && self.menu.numberOfItems > 0) {
        image = [self.menu itemAtIndex:0].image;
    }

    BOOL showChevron = (NSWidth(cellFrame) >= 24.0);
    CGFloat chevronW = showChevron ? 10.0 : 0.0;

    if (image) {
        CGFloat maxW = MAX(12.0, NSWidth(cellFrame) - chevronW - 4.0);
        CGFloat maxH = MAX(12.0, NSHeight(cellFrame) - 4.0);
        CGFloat maxSide = image.isTemplate ? MIN(MIN(maxW, maxH), 20.0) : MIN(MIN(maxW, maxH), 34.0);
        NSSize drawSize = HorosAspectFitSize(image.size, maxSide);
        CGFloat totalW = drawSize.width + (showChevron ? (chevronW + 1.0) : 0.0);
        CGFloat startX = round(NSMidX(cellFrame) - totalW * 0.5);
        CGFloat startY = round(NSMidY(cellFrame) - drawSize.height * 0.5);
        NSRect iconRect = NSMakeRect(startX, startY, drawSize.width, drawSize.height);

        if (image.isTemplate) {
            NSColor *tint = isEnabled ? [NSColor labelColor] : [NSColor tertiaryLabelColor];
            NSImage *tinted = HorosTintedImage(image, tint, drawSize);
            [tinted drawInRect:iconRect
                      fromRect:NSZeroRect
                     operation:NSCompositingOperationSourceOver
                      fraction:alpha
                respectFlipped:YES
                         hints:nil];
        } else {
            [image drawInRect:iconRect
                     fromRect:NSZeroRect
                    operation:NSCompositingOperationSourceOver
                     fraction:alpha
               respectFlipped:YES
                        hints:nil];
        }

        if (showChevron) {
            NSImage *chevron = [HorosLucideIcons iconNamed:@"chevron-down" size:9.0 strokeWidth:2.0];
            if (chevron) {
                NSColor *tint = isEnabled ? [NSColor secondaryLabelColor] : [NSColor tertiaryLabelColor];
                NSImage *tintedChev = HorosTintedImage(chevron, tint, NSMakeSize(9.0, 9.0));
                NSRect chevRect = NSMakeRect(NSMaxX(iconRect) + 1.0,
                                             round(NSMidY(cellFrame) - 4.5),
                                             9.0,
                                             9.0);
                [tintedChev drawInRect:chevRect
                              fromRect:NSZeroRect
                             operation:NSCompositingOperationSourceOver
                              fraction:alpha
                        respectFlipped:YES
                                 hints:nil];
            }
        }
    } else {
        // Pure chevron popup (e.g. popupRoi dropdown trigger)
        NSImage *chevron = [HorosLucideIcons iconNamed:@"chevron-down" size:12.0 strokeWidth:2.0];
        if (chevron) {
            NSColor *tint = isEnabled ? [NSColor secondaryLabelColor] : [NSColor tertiaryLabelColor];
            NSImage *tintedChev = HorosTintedImage(chevron, tint, NSMakeSize(12.0, 12.0));
            NSRect chevRect = NSMakeRect(round(NSMidX(cellFrame) - 6.0),
                                         round(NSMidY(cellFrame) - 6.0),
                                         12.0,
                                         12.0);
            [tintedChev drawInRect:chevRect
                          fromRect:NSZeroRect
                         operation:NSCompositingOperationSourceOver
                          fraction:alpha
                    respectFlipped:YES
                             hints:nil];
        }
    }
}

@end

#pragma mark - HorosToolbarIconButton

@interface HorosToolbarIconButton ()
@property (nonatomic, assign) BOOL hovered;
@property (nonatomic, assign) BOOL pressed;
@property (nonatomic, retain, nullable) NSTrackingArea *hoverTrackingArea;
@end

@implementation HorosToolbarIconButton

- (instancetype)initWithFrame:(NSRect)frameRect
{
    self = [super initWithFrame:frameRect];
    if (self) {
        _showsLabel = YES;
        _enabled = YES;
        _active = NO;
        _iconPointSize = 18.0;
    }
    return self;
}

- (void)dealloc
{
    [_iconImage release];
    [_labelText release];
    [_hoverTrackingArea release];
    [super dealloc];
}

- (BOOL)isFlipped
{
    return YES;
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event
{
    return YES;
}

- (void)updateTrackingAreas
{
    [super updateTrackingAreas];
    if (self.hoverTrackingArea) {
        [self removeTrackingArea:self.hoverTrackingArea];
        self.hoverTrackingArea = nil;
    }
    NSTrackingAreaOptions opts = NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect;
    NSTrackingArea *area = [[[NSTrackingArea alloc] initWithRect:self.bounds
                                                         options:opts
                                                           owner:self
                                                        userInfo:nil] autorelease];
    [self addTrackingArea:area];
    self.hoverTrackingArea = area;
}

- (void)mouseEntered:(NSEvent *)event
{
    if (!self.hovered) {
        self.hovered = YES;
        [self setNeedsDisplay:YES];
    }
}

- (void)mouseExited:(NSEvent *)event
{
    if (self.hovered || self.pressed) {
        self.hovered = NO;
        self.pressed = NO;
        [self setNeedsDisplay:YES];
    }
}

- (void)mouseDown:(NSEvent *)event
{
    if (!self.enabled) return;
    self.pressed = YES;
    [self setNeedsDisplay:YES];
}

- (void)mouseUp:(NSEvent *)event
{
    if (!self.enabled) {
        self.pressed = NO;
        return;
    }
    BOOL wasPressed = self.pressed;
    self.pressed = NO;
    [self setNeedsDisplay:YES];

    NSPoint pt = [self convertPoint:event.locationInWindow fromView:nil];
    if (wasPressed && NSPointInRect(pt, self.bounds)) {
        [self triggerAction];
    }
}

- (void)triggerAction
{
    if (self.clickAction != NULL) {
        id sender = (id)self.representedToolbarItem ?: self;
        [NSApp sendAction:self.clickAction to:self.clickTarget from:sender];
        return;
    }
    NSToolbarItem *item = self.representedToolbarItem;
    if (item && item.action != NULL) {
        [NSApp sendAction:item.action to:item.target from:item];
    }
}

- (void)setIconImage:(NSImage *)iconImage
{
    if (_iconImage != iconImage) {
        [_iconImage release];
        _iconImage = [iconImage retain];
        [self setNeedsDisplay:YES];
    }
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
        [self setNeedsDisplay:YES];
    }
}

- (void)setEnabled:(BOOL)enabled
{
    if (_enabled != enabled) {
        _enabled = enabled;
        [self setNeedsDisplay:YES];
    }
}

- (void)setActive:(BOOL)active
{
    if (_active != active) {
        _active = active;
        [self setNeedsDisplay:YES];
    }
}

- (NSSize)idealSize
{
    CGFloat minWidth = self.showsLabel ? 48.0 : 34.0;
    CGFloat maxWidth = 96.0;
    CGFloat width = minWidth;

    if (self.showsLabel && self.labelText.length > 0) {
        NSFont *font = [NSFont systemFontOfSize:9.5 weight:NSFontWeightMedium];
        NSSize textSize = [self.labelText sizeWithAttributes:@{ NSFontAttributeName: font }];
        width = MAX(minWidth, MIN(maxWidth, ceil(textSize.width) + 14.0));
    }

    CGFloat height = self.showsLabel ? 50.0 : 34.0;
    return NSMakeSize(width, height);
}

- (void)drawRect:(NSRect)dirtyRect
{
    // ZERO background fill, ZERO rounded corners.
    NSRect bounds = self.bounds;
    BOOL enabled = self.enabled;

    // Determine icon & label colors
    NSColor *iconTint = nil;
    NSColor *labelColor = nil;
    CGFloat alpha = 1.0;

    if (!enabled) {
        iconTint = [NSColor tertiaryLabelColor];
        labelColor = [NSColor tertiaryLabelColor];
        alpha = 0.42;
    } else if (self.active) {
        iconTint = [NSColor controlAccentColor];
        labelColor = [NSColor controlAccentColor];
    } else if (self.pressed) {
        iconTint = [NSColor controlAccentColor];
        labelColor = [NSColor labelColor];
        alpha = 0.85;
    } else if (self.hovered) {
        iconTint = [NSColor labelColor];
        labelColor = [NSColor labelColor];
    } else {
        iconTint = [[NSColor labelColor] colorWithAlphaComponent:0.84];
        labelColor = [NSColor secondaryLabelColor];
    }

    // Draw icon
    if (self.iconImage) {
        CGFloat targetSide = self.iconPointSize > 0 ? self.iconPointSize : 18.0;
        NSSize drawSize = HorosAspectFitSize(self.iconImage.size, targetSide);
        CGFloat iconX = round(NSMidX(bounds) - drawSize.width * 0.5);
        CGFloat iconBandH = self.showsLabel ? MAX(18.0, NSHeight(bounds) - 15.0) : NSHeight(bounds);
        CGFloat iconY = round((iconBandH - drawSize.height) * 0.5);
        NSRect iconRect = NSMakeRect(iconX, iconY, drawSize.width, drawSize.height);

        if (self.iconImage.isTemplate) {
            NSImage *tinted = HorosTintedImage(self.iconImage, iconTint, drawSize);
            [tinted drawInRect:iconRect
                      fromRect:NSZeroRect
                     operation:NSCompositingOperationSourceOver
                      fraction:alpha
                respectFlipped:YES
                         hints:nil];
        } else {
            [self.iconImage drawInRect:iconRect
                              fromRect:NSZeroRect
                             operation:NSCompositingOperationSourceOver
                              fraction:alpha
                        respectFlipped:YES
                                 hints:nil];
        }
    }

    // Draw crisp micro-label below icon
    if (self.showsLabel && self.labelText.length > 0) {
        NSFont *font = [NSFont systemFontOfSize:9.5 weight:self.hovered || self.active ? NSFontWeightSemibold : NSFontWeightMedium];
        NSMutableParagraphStyle *para = [[[NSMutableParagraphStyle alloc] init] autorelease];
        para.alignment = NSTextAlignmentCenter;
        para.lineBreakMode = NSLineBreakByTruncatingTail;

        NSDictionary *attrs = @{
            NSFontAttributeName: font,
            NSForegroundColorAttributeName: labelColor,
            NSParagraphStyleAttributeName: para
        };

        NSRect labelRect = NSMakeRect(2.0, NSHeight(bounds) - 14.0, NSWidth(bounds) - 4.0, 13.0);
        [self.labelText drawInRect:labelRect withAttributes:attrs];
    }

    // Subtle sharp 2px bottom indicator line ONLY on active or hovered state (zero pill, zero corners)
    if (enabled && (self.active || self.hovered)) {
        CGFloat lineW = MIN(NSWidth(bounds) - 10.0, 22.0);
        if (lineW > 6.0) {
            NSRect lineRect = NSMakeRect(round(NSMidX(bounds) - lineW * 0.5),
                                         NSHeight(bounds) - 2.0,
                                         lineW,
                                         2.0);
            NSColor *barColor = self.active
                ? [NSColor controlAccentColor]
                : [[NSColor labelColor] colorWithAlphaComponent:0.25];
            [barColor setFill];
            NSRectFillUsingOperation(lineRect, NSCompositingOperationSourceOver);
        }
    }
}

#pragma mark - Accessibility

- (NSString *)accessibilityLabel
{
    return self.labelText ?: self.toolTip ?: @"";
}

- (NSAccessibilityRole)accessibilityRole
{
    return NSAccessibilityButtonRole;
}

- (BOOL)accessibilityPerformPress
{
    if (!self.enabled) return NO;
    [self triggerAction];
    return YES;
}

@end

#pragma mark - HorosModernControls

@implementation HorosModernControls

+ (nullable NSImage *)modernIconForToolbarItem:(NSToolbarItem *)item
                                     pointSize:(CGFloat)pointSize
                               useLegacyIcons:(BOOL)useLegacy
{
    if (!item) return nil;

    if (!useLegacy) {
        // First inspect current image name (handles dynamic swaps like Play -> Pause, Sync -> SyncLock)
        NSString *imageName = item.image.name;
        if (imageName.length > 0) {
            NSImage *byImg = [HorosLucideIcons iconForHorosIdentifier:imageName size:pointSize];
            if (byImg) return byImg;
        }
        // Next inspect item identifier
        NSImage *byIdent = [HorosLucideIcons iconForHorosIdentifier:item.itemIdentifier size:pointSize];
        if (byIdent) return byIdent;
    }

    // Fallback: return original/plugin image cleanly scaled
    NSImage *img = item.image;
    if (!img && item.itemIdentifier.length > 0) {
        img = [NSImage imageNamed:item.itemIdentifier];
    }
    if (!img) return nil;

    NSSize s = img.size;
    CGFloat maxSide = MAX(s.width, s.height);
    if (isfinite(maxSide) && maxSide > pointSize + 4.0) {
        NSImage *scaled = [[img copy] autorelease];
        scaled.size = HorosAspectFitSize(s, pointSize);
        return scaled;
    }
    return img;
}

+ (void)installFlatToolCellOnButton:(NSButton *)button showsUnderline:(BOOL)showsUnderline
{
    if (!button) return;
    if ([button.cell isKindOfClass:[HorosFlatToolButtonCell class]]) {
        return;
    }

    NSButtonCell *oldCell = [button.cell isKindOfClass:[NSButtonCell class]] ? (NSButtonCell *)button.cell : nil;
    if (!oldCell) return;

    // Never touch checkboxes or radio buttons
    NSString *role = [oldCell accessibilityRole];
    if ([role isEqualToString:NSAccessibilityCheckBoxRole] ||
        [role isEqualToString:NSAccessibilityRadioButtonRole]) {
        return;
    }

    // Preserve original image name for legacy toggle
    if (oldCell.image && !objc_getAssociatedObject(button, &kHorosOriginalCellImageKey)) {
        objc_setAssociatedObject(button, &kHorosOriginalCellImageKey, oldCell.image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    NSImage *origImage = objc_getAssociatedObject(button, &kHorosOriginalCellImageKey) ?: oldCell.image;
    NSString *imgName = origImage.name;
    NSImage *lucide = [HorosLucideIcons iconForHorosIdentifier:imgName size:17.0];

    HorosFlatToolButtonCell *newCell = [[[HorosFlatToolButtonCell alloc] init] autorelease];
    newCell.showsActiveUnderline = showsUnderline;
    newCell.title = oldCell.title ?: @"";
    newCell.image = lucide ?: origImage;
    NSImage *altLucide = oldCell.alternateImage ? [HorosLucideIcons iconForHorosIdentifier:oldCell.alternateImage.name size:17.0] : nil;
    newCell.alternateImage = altLucide ?: (lucide ?: oldCell.alternateImage);
    newCell.imagePosition = NSImageOnly;
    newCell.highlightsBy = oldCell.highlightsBy;
    newCell.showsStateBy = oldCell.showsStateBy;
    newCell.target = oldCell.target;
    newCell.action = oldCell.action;
    newCell.tag = oldCell.tag;
    newCell.enabled = oldCell.isEnabled;
    newCell.state = oldCell.state;
    newCell.continuous = oldCell.isContinuous;
    newCell.keyEquivalent = oldCell.keyEquivalent ?: @"";
    newCell.keyEquivalentModifierMask = oldCell.keyEquivalentModifierMask;
    newCell.representedObject = oldCell.representedObject;

    button.cell = newCell;
    button.bordered = NO;
}

+ (void)installFlatToolCellsOnMatrix:(NSMatrix *)matrix
{
    if (!matrix) return;

    // Skip radio-button matrices (e.g. Annotations None/Basic/Graphic/Full, Left/Right Button, 8/12 Bit)
    NSCell *proto = matrix.prototype;
    if ([proto isKindOfClass:[NSButtonCell class]]) {
        NSString *role = [proto accessibilityRole];
        if ([role isEqualToString:NSAccessibilityRadioButtonRole] ||
            [role isEqualToString:NSAccessibilityCheckBoxRole]) {
            // Polish radio matrix typography cleanly without replacing radio cells
            NSFont *compactFont = [NSFont systemFontOfSize:10.0 weight:NSFontWeightMedium];
            for (NSCell *c in matrix.cells) {
                if ([c isKindOfClass:[NSButtonCell class]]) {
                    c.font = compactFont;
                }
            }
            return;
        }
    }

    // Check whether this matrix contains icon tool cells (e.g. toolsMatrix, orientationMatrix)
    BOOL hasImageCells = NO;
    for (NSCell *c in matrix.cells) {
        if ([c isKindOfClass:[NSButtonCell class]] && c.image != nil) {
            hasImageCells = YES;
            break;
        }
    }
    if (!hasImageCells) return;

    NSInteger rows = matrix.numberOfRows;
    NSInteger cols = matrix.numberOfColumns;
    NSInteger selectedRow = matrix.selectedRow;
    NSInteger selectedCol = matrix.selectedColumn;

    for (NSInteger r = 0; r < rows; r++) {
        for (NSInteger c = 0; c < cols; c++) {
            NSCell *existing = [matrix cellAtRow:r column:c];
            if (![existing isKindOfClass:[NSButtonCell class]]) continue;
            NSButtonCell *oldCell = (NSButtonCell *)existing;

            if (oldCell.image && !objc_getAssociatedObject(oldCell, &kHorosOriginalCellImageKey)) {
                objc_setAssociatedObject(oldCell, &kHorosOriginalCellImageKey, oldCell.image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            NSImage *origImage = objc_getAssociatedObject(oldCell, &kHorosOriginalCellImageKey) ?: oldCell.image;
            NSImage *lucide = [HorosLucideIcons iconForHorosIdentifier:origImage.name size:17.0];

            if ([oldCell isKindOfClass:[HorosFlatToolButtonCell class]]) {
                if (lucide) oldCell.image = lucide;
                continue;
            }

            HorosFlatToolButtonCell *flat = [[[HorosFlatToolButtonCell alloc] init] autorelease];
            flat.showsActiveUnderline = YES;
            flat.title = oldCell.title ?: @"";
            flat.image = lucide ?: origImage;
            flat.imagePosition = NSImageOnly;
            flat.tag = oldCell.tag;
            flat.target = oldCell.target;
            flat.action = oldCell.action;
            flat.enabled = oldCell.isEnabled;
            flat.state = oldCell.state;
            flat.representedObject = oldCell.representedObject;
            if (origImage) {
                objc_setAssociatedObject(flat, &kHorosOriginalCellImageKey, origImage, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }

            NSString *toolTip = [matrix toolTipForCell:oldCell];
            [matrix putCell:flat atRow:r column:c];
            if (toolTip.length > 0) {
                [matrix setToolTip:toolTip forCell:flat];
            }
        }
    }

    if (selectedRow >= 0 && selectedCol >= 0) {
        [matrix selectCellAtRow:selectedRow column:selectedCol];
    }
    matrix.drawsBackground = NO;
    matrix.drawsCellBackground = NO;
    [matrix setNeedsDisplay:YES];
}

+ (void)installFlatPopUpCellOnPopUp:(NSPopUpButton *)popUp iconOnly:(BOOL)iconOnly chevronOnly:(BOOL)chevronOnly
{
    if (!popUp) return;

    // Upgrade menu item icons (e.g. ReconstructionView's "3D" gear icon -> Lucide "boxes")
    for (NSMenuItem *mi in popUp.itemArray) {
        if (mi.image) {
            if (!objc_getAssociatedObject(mi, &kHorosOriginalMenuItemImageKey)) {
                objc_setAssociatedObject(mi, &kHorosOriginalMenuItemImageKey, mi.image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            NSImage *orig = objc_getAssociatedObject(mi, &kHorosOriginalMenuItemImageKey);
            NSImage *lucide = [HorosLucideIcons iconForHorosIdentifier:orig.name size:18.0];
            if (lucide) {
                mi.image = lucide;
            }
        }
    }

    if ([popUp.cell isKindOfClass:[HorosFlatPopUpButtonCell class]]) {
        HorosFlatPopUpButtonCell *existing = (HorosFlatPopUpButtonCell *)popUp.cell;
        existing.iconOnlyMode = iconOnly;
        existing.chevronOnlyMode = chevronOnly;
        return;
    }

    NSPopUpButtonCell *oldCell = [popUp.cell isKindOfClass:[NSPopUpButtonCell class]] ? (NSPopUpButtonCell *)popUp.cell : nil;
    if (!oldCell) return;

    // Preserve cells that own Cocoa Bindings directly (e.g., windowsTilingMenu / seriesPopupMenu)
    BOOL hasCellBinding = NO;
    for (NSBindingName b in oldCell.exposedBindings) {
        if ([oldCell infoForBinding:b] != nil) {
            hasCellBinding = YES;
            break;
        }
    }
    if (hasCellBinding) {
        popUp.bordered = NO;
        oldCell.bordered = NO;
        if (iconOnly) {
            oldCell.arrowPosition = NSPopUpArrowAtBottom;
        }
        [popUp setNeedsDisplay:YES];
        return;
    }

    HorosFlatPopUpButtonCell *flat = [[[HorosFlatPopUpButtonCell alloc] initTextCell:oldCell.title ?: @""
                                                                           pullsDown:oldCell.pullsDown] autorelease];
    flat.iconOnlyMode = iconOnly;
    flat.chevronOnlyMode = chevronOnly;
    flat.menu = oldCell.menu;
    flat.target = oldCell.target;
    flat.action = oldCell.action;
    flat.tag = oldCell.tag;
    flat.enabled = oldCell.isEnabled;
    flat.usesItemFromMenu = oldCell.usesItemFromMenu;
    flat.autoenablesItems = oldCell.autoenablesItems;
    flat.altersStateOfSelectedItem = oldCell.altersStateOfSelectedItem;
    flat.preferredEdge = oldCell.preferredEdge;
    flat.arrowPosition = (iconOnly || chevronOnly) ? NSPopUpNoArrow : NSPopUpArrowAtBottom;
    flat.bordered = NO;
    flat.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];

    NSInteger selectedIndex = popUp.indexOfSelectedItem;
    popUp.cell = flat;
    if (!flat.pullsDown && selectedIndex >= 0 && selectedIndex < popUp.numberOfItems) {
        [popUp selectItemAtIndex:selectedIndex];
    }
    popUp.bordered = NO;
    [popUp setNeedsDisplay:YES];
}

+ (void)modernizeViewSubtree:(NSView *)view forIdentifier:(nullable NSString *)identifier
{
    if (!view) return;

    if ([view isKindOfClass:[NSMatrix class]]) {
        [self installFlatToolCellsOnMatrix:(NSMatrix *)view];
    } else if ([view isKindOfClass:[NSPopUpButton class]]) {
        NSPopUpButton *popUp = (NSPopUpButton *)view;
        BOOL isChevronOnly = (NSWidth(popUp.frame) <= 24.0);
        BOOL isIconOnly = NO;
        if (!isChevronOnly) {
            if ([identifier isEqualToString:@"Reconstruction"] ||
                [identifier isEqualToString:@"WindowsTiling"] ||
                [identifier isEqualToString:@"SeriesPopup"]) {
                isIconOnly = YES;
            } else if (popUp.pullsDown && popUp.numberOfItems > 0 && [popUp itemAtIndex:0].title.length == 0 && [popUp itemAtIndex:0].image != nil) {
                isIconOnly = YES;
            }
        }
        [self installFlatPopUpCellOnPopUp:popUp iconOnly:isIconOnly chevronOnly:isChevronOnly];
    } else if ([view isKindOfClass:[NSButton class]]) {
        NSButton *btn = (NSButton *)view;
        NSString *role = [btn.cell accessibilityRole];
        if ([role isEqualToString:NSAccessibilityCheckBoxRole] ||
            [role isEqualToString:NSAccessibilityRadioButtonRole]) {
            btn.font = [NSFont systemFontOfSize:10.0 weight:NSFontWeightMedium];
        } else if (btn.image != nil && (btn.title.length == 0 || btn.imagePosition == NSImageOnly)) {
            BOOL showUnderline = [identifier isEqualToString:@"PropagateSettings"] ||
                                 [identifier isEqualToString:@"Shutter"];
            [self installFlatToolCellOnButton:btn showsUnderline:showUnderline];
        } else if (btn.isBordered) {
            btn.bezelStyle = NSBezelStyleSmallSquare;
            btn.font = [NSFont systemFontOfSize:10.5 weight:NSFontWeightMedium];
        }
    } else if ([view isKindOfClass:[NSTextField class]]) {
        NSTextField *tf = (NSTextField *)view;
        if (!tf.isEditable && !tf.isBezeled && !tf.isBordered) {
            // Crisp tabular-digit micro-label for readouts & captions (e.g. WL/WW:, 10.0 im/s, 0.0 mm)
            CGFloat sz = tf.font ? MIN(tf.font.pointSize, 10.5) : 10.0;
            if (sz < 9.5) sz = 9.5;
            tf.font = [NSFont monospacedDigitSystemFontOfSize:sz weight:NSFontWeightMedium];
            tf.textColor = [NSColor secondaryLabelColor];
        }
    } else if ([view isKindOfClass:[NSSegmentedControl class]]) {
        NSSegmentedControl *seg = (NSSegmentedControl *)view;
        seg.segmentStyle = NSSegmentStyleSmallSquare;
        NSMutableArray<NSString *> *origNames = objc_getAssociatedObject(seg, &kHorosOriginalSegmentImageNamesKey);
        if (!origNames) {
            origNames = [NSMutableArray arrayWithCapacity:(NSUInteger)MAX(seg.segmentCount, 0)];
            for (NSInteger i = 0; i < seg.segmentCount; i++) {
                NSImage *img = [seg imageForSegment:i];
                [origNames addObject:(img.name ?: @"")];
            }
            objc_setAssociatedObject(seg, &kHorosOriginalSegmentImageNamesKey, origNames, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        for (NSInteger i = 0; i < seg.segmentCount; i++) {
            NSImage *img = [seg imageForSegment:i];
            if (img.name.length > 0) {
                NSImage *lucide = [HorosLucideIcons iconForHorosIdentifier:img.name size:15.0];
                if (lucide) {
                    [seg setImage:lucide forSegment:i];
                }
            }
        }
    } else if ([view isKindOfClass:[NSSearchField class]]) {
        NSSearchField *sf = (NSSearchField *)view;
        sf.bezelStyle = NSTextFieldSquareBezel;
        sf.wantsLayer = YES;
        sf.layer.cornerRadius = 0.0;
        sf.layer.masksToBounds = YES;
    }

    NSArray<NSView *> *subviews = [[view.subviews copy] autorelease];
    for (NSView *sub in subviews) {
        [self modernizeViewSubtree:sub forIdentifier:identifier];
    }
}

+ (void)detachConstraintsInView:(NSView *)container
{
    if (!container) return;
    if (container.constraints.count > 0) {
        [container removeConstraints:[[container.constraints copy] autorelease]];
    }
    for (NSView *sub in container.subviews) {
        if (sub.constraints.count > 0) {
            [sub removeConstraints:[[sub.constraints copy] autorelease]];
        }
        sub.translatesAutoresizingMaskIntoConstraints = YES;
        sub.autoresizingMask = NSViewNotSizable;
    }
}

+ (BOOL)polishSpacingForCustomView:(NSView *)view identifier:(nullable NSString *)identifier
{
    if (!view || identifier.length == 0) return NO;

    BOOL didPolish = NO;

    if ([identifier isEqualToString:@"Annotations"]) {
        NSMatrix *radioMatrix = nil;
        for (NSView *sub in view.subviews) {
            if ([sub isKindOfClass:[NSMatrix class]]) {
                radioMatrix = (NSMatrix *)sub;
                break;
            }
        }
        if (radioMatrix && radioMatrix.numberOfColumns == 2) {
            [self detachConstraintsInView:view];
            radioMatrix.autorecalculatesCellSize = NO;
            radioMatrix.cellSize = NSMakeSize(74.0, 19.0);
            radioMatrix.intercellSpacing = NSMakeSize(12.0, 2.0);
            [radioMatrix sizeToCells];
            NSSize ms = radioMatrix.frame.size;
            radioMatrix.frame = NSMakeRect(4.0, 2.0, ceil(ms.width), ceil(ms.height));
            view.frame = NSMakeRect(0.0, 0.0, ceil(ms.width) + 8.0, ceil(ms.height) + 4.0);
            didPolish = YES;
        }
    } else if ([identifier isEqualToString:@"Patient"]) {
        NSButton *prevBtn = nil;
        NSButton *nextBtn = nil;
        for (NSView *sub in view.subviews) {
            if ([sub isKindOfClass:[NSButton class]]) {
                NSButton *b = (NSButton *)sub;
                if (b.tag < 0) prevBtn = b;
                else nextBtn = b;
            }
        }
        if (prevBtn && nextBtn) {
            [self detachConstraintsInView:view];
            prevBtn.frame = NSMakeRect(2.0, 2.0, 28.0, 30.0);
            nextBtn.frame = NSMakeRect(38.0, 2.0, 28.0, 30.0);
            view.frame = NSMakeRect(0.0, 0.0, 68.0, 34.0);
            didPolish = YES;
        }
    } else if ([identifier isEqualToString:@"Tools"]) {
        NSMatrix *iconMatrix = nil;
        NSMatrix *radioMatrix = nil;
        NSPopUpButton *roiPop = nil;
        for (NSView *sub in view.subviews) {
            if ([sub isKindOfClass:[NSMatrix class]]) {
                NSMatrix *m = (NSMatrix *)sub;
                if (m.numberOfColumns >= 4) iconMatrix = m;
                else radioMatrix = m;
            } else if ([sub isKindOfClass:[NSPopUpButton class]]) {
                roiPop = (NSPopUpButton *)sub;
            }
        }
        if (iconMatrix) {
            [self detachConstraintsInView:view];
            BOOL compactRow = (iconMatrix.numberOfColumns > 6);
            CGFloat padX = 8.0;
            iconMatrix.autorecalculatesCellSize = NO;
            iconMatrix.cellSize = NSMakeSize(compactRow ? 32.0 : 34.0, 26.0);
            iconMatrix.intercellSpacing = NSMakeSize(compactRow ? 6.0 : 8.0, 0.0);
            [iconMatrix sizeToCells];
            CGFloat iconW = ceil(NSWidth(iconMatrix.frame));
            CGFloat roiPopGap = 2.0;
            CGFloat roiPopW = 18.0;
            CGFloat totalW = padX + iconW + (roiPop ? (roiPopGap + roiPopW) : 0.0) + padX;
            CGFloat topY = radioMatrix ? 22.0 : 6.0;
            iconMatrix.frame = NSMakeRect(padX, topY, iconW, 26.0);
            if (roiPop) {
                roiPop.frame = NSMakeRect(padX + iconW + roiPopGap, topY + 3.0, roiPopW, 20.0);
            }
            if (radioMatrix) {
                radioMatrix.autorecalculatesCellSize = NO;
                radioMatrix.cellSize = NSMakeSize(102.0, 17.0);
                radioMatrix.intercellSpacing = NSMakeSize(18.0, 0.0);
                [radioMatrix sizeToCells];
                CGFloat rw = ceil(NSWidth(radioMatrix.frame));
                totalW = MAX(totalW, rw + padX * 2.0);
                radioMatrix.frame = NSMakeRect(round((totalW - rw) * 0.5), 1.0, rw, 17.0);
            }
            view.frame = NSMakeRect(0.0, 0.0, totalW, radioMatrix ? 50.0 : 38.0);
            didPolish = YES;
        }
    } else if ([identifier isEqualToString:@"WLWW"]) {
        NSMutableArray<NSTextField *> *labels = [NSMutableArray array];
        NSMutableArray<NSPopUpButton *> *popUps = [NSMutableArray array];
        for (NSView *sub in view.subviews) {
            if ([sub isKindOfClass:[NSTextField class]]) {
                [labels addObject:(NSTextField *)sub];
            } else if ([sub isKindOfClass:[NSPopUpButton class]]) {
                [popUps addObject:(NSPopUpButton *)sub];
            }
        }
        if (labels.count == 3 && popUps.count == 3) {
            NSComparator topToBottom = ^NSComparisonResult(NSView *a, NSView *b) {
                if (NSMinY(a.frame) > NSMinY(b.frame)) return NSOrderedAscending;
                if (NSMinY(a.frame) < NSMinY(b.frame)) return NSOrderedDescending;
                return NSOrderedSame;
            };
            [labels sortUsingComparator:topToBottom];
            [popUps sortUsingComparator:topToBottom];

            [self detachConstraintsInView:view];
            const CGFloat rowY[3] = { 33.0, 17.0, 1.0 };
            for (NSUInteger i = 0; i < 3; i++) {
                NSTextField *lbl = labels[i];
                NSPopUpButton *pop = popUps[i];
                lbl.alignment = NSTextAlignmentRight;
                lbl.frame = NSMakeRect(0.0, rowY[i] + 1.0, 52.0, 13.0);
                pop.frame = NSMakeRect(60.0, rowY[i], 112.0, 15.0);
            }
            view.frame = NSMakeRect(0.0, 0.0, 174.0, 50.0);
            didPolish = YES;
        }
    } else if ([identifier isEqualToString:@"Orientation"]) {
        NSMatrix *orientMatrix = nil;
        for (NSView *sub in view.subviews) {
            if ([sub isKindOfClass:[NSMatrix class]]) {
                orientMatrix = (NSMatrix *)sub;
                break;
            }
        }
        if (orientMatrix) {
            [self detachConstraintsInView:view];
            orientMatrix.autorecalculatesCellSize = NO;
            orientMatrix.cellSize = NSMakeSize(32.0, 32.0);
            orientMatrix.intercellSpacing = NSMakeSize(8.0, 0.0);
            [orientMatrix sizeToCells];
            NSSize ms = orientMatrix.frame.size;
            orientMatrix.frame = NSMakeRect(4.0, 4.0, ceil(ms.width), ceil(ms.height));
            view.frame = NSMakeRect(0.0, 0.0, ceil(ms.width) + 8.0, ceil(ms.height) + 8.0);
            didPolish = YES;
        }
    } else if ([identifier isEqualToString:@"Fusion"]) {
        NSButton *modeCheck = nil;
        NSPopUpButton *modePop = nil;
        NSSlider *slider = nil;
        NSMutableArray<NSTextField *> *fields = [NSMutableArray array];
        for (NSView *sub in view.subviews) {
            if ([sub isKindOfClass:[NSPopUpButton class]]) modePop = (NSPopUpButton *)sub;
            else if ([sub isKindOfClass:[NSButton class]]) modeCheck = (NSButton *)sub;
            else if ([sub isKindOfClass:[NSSlider class]]) slider = (NSSlider *)sub;
            else if ([sub isKindOfClass:[NSTextField class]]) [fields addObject:(NSTextField *)sub];
        }
        if (modeCheck && modePop && slider && fields.count == 2) {
            [fields sortUsingComparator:^NSComparisonResult(NSView *a, NSView *b) {
                return (NSMinX(a.frame) < NSMinX(b.frame)) ? NSOrderedAscending : NSOrderedDescending;
            }];
            [self detachConstraintsInView:view];
            modeCheck.frame = NSMakeRect(0.0, 24.0, 58.0, 18.0);
            modePop.frame = NSMakeRect(64.0, 25.0, 174.0, 16.0);
            fields[0].alignment = NSTextAlignmentRight;
            fields[0].frame = NSMakeRect(0.0, 5.0, 28.0, 13.0);
            slider.frame = NSMakeRect(34.0, 4.0, 142.0, 16.0);
            fields[1].alignment = NSTextAlignmentLeft;
            fields[1].frame = NSMakeRect(182.0, 5.0, 56.0, 13.0);
            view.frame = NSMakeRect(0.0, 0.0, 240.0, 44.0);
            didPolish = YES;
        }
    } else if ([identifier isEqualToString:@"Speed"]) {
        NSButton *loopCheck = nil;
        NSTextField *rateField = nil;
        NSSlider *slider = nil;
        for (NSView *sub in view.subviews) {
            if ([sub isKindOfClass:[NSButton class]]) loopCheck = (NSButton *)sub;
            else if ([sub isKindOfClass:[NSTextField class]]) rateField = (NSTextField *)sub;
            else if ([sub isKindOfClass:[NSSlider class]]) slider = (NSSlider *)sub;
        }
        if (loopCheck && rateField && slider) {
            [self detachConstraintsInView:view];
            loopCheck.frame = NSMakeRect(0.0, 24.0, 56.0, 18.0);
            rateField.alignment = NSTextAlignmentRight;
            rateField.frame = NSMakeRect(64.0, 26.0, 68.0, 13.0);
            slider.frame = NSMakeRect(2.0, 4.0, 128.0, 16.0);
            view.frame = NSMakeRect(0.0, 0.0, 134.0, 44.0);
            didPolish = YES;
        }
    }

    return didPolish;
}

+ (void)modernizeToolbarCustomView:(NSView *)view forIdentifier:(nullable NSString *)identifier
{
    if (!view) return;
    [self modernizeViewSubtree:view forIdentifier:identifier];
    BOOL didInitialPolish = NO;
    if (!objc_getAssociatedObject(view, &kHorosCustomViewModernizedKey)) {
        if ([self polishSpacingForCustomView:view identifier:identifier]) {
            objc_setAssociatedObject(view, &kHorosCustomViewPolishedSizeKey, [NSValue valueWithSize:view.frame.size], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            didInitialPolish = YES;
        }
        objc_setAssociatedObject(view, &kHorosCustomViewModernizedKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        // Restore polished size if AppKit's NSToolbar clamped the view back to its legacy XIB minSize/maxSize.
        NSValue *polishedValue = objc_getAssociatedObject(view, &kHorosCustomViewPolishedSizeKey);
        if (polishedValue) {
            NSSize polishedSize = polishedValue.sizeValue;
            if (fabs(NSWidth(view.frame) - polishedSize.width) > 0.5 ||
                fabs(NSHeight(view.frame) - polishedSize.height) > 0.5) {
                view.frame = NSMakeRect(NSMinX(view.frame), NSMinY(view.frame), polishedSize.width, polishedSize.height);
            }
        }
    }
    [self applyIconSpecificTooltipsToCustomView:view forIdentifier:identifier forceRefresh:didInitialPolish];
}

#pragma mark - Icon-Specific Tooltips

+ (nullable NSString *)toolTipForToolMode:(NSInteger)toolMode
{
    switch (toolMode) {
        case 0:  return NSLocalizedString(@"Window Level / Width (⌥ + drag)", nil);        // tWL
        case 1:  return NSLocalizedString(@"Pan / Move (⌘ + drag)", nil);                  // tTranslate
        case 2:  return NSLocalizedString(@"Zoom (⇧ + drag)", nil);                        // tZoom
        case 3:  return NSLocalizedString(@"Rotate (⌘ + ⌥ + drag)", nil);                  // tRotate
        case 4:  return NSLocalizedString(@"Stack / Scroll Through Slices", nil);          // tNext
        case 5:  return NSLocalizedString(@"Length Measurement", nil);                     // tMesure
        case 6:  return NSLocalizedString(@"Rectangle ROI", nil);                          // tROI
        case 7:  return NSLocalizedString(@"3D Rotate (around focal point)", nil);         // t3DRotate
        case 8:  return NSLocalizedString(@"Move Crosshair Planes (Space to toggle)", nil);// tCross
        case 9:  return NSLocalizedString(@"Oval ROI", nil);                               // tOval
        case 10: return NSLocalizedString(@"Open Polygon ROI", nil);                       // tOPolygon
        case 11: return NSLocalizedString(@"Closed Polygon ROI", nil);                     // tCPolygon
        case 12: return NSLocalizedString(@"Angle Measurement", nil);                      // tAngle
        case 13: return NSLocalizedString(@"Text Annotation", nil);                        // tText
        case 14: return NSLocalizedString(@"Arrow Annotation", nil);                       // tArrow
        case 15: return NSLocalizedString(@"Pencil ROI", nil);                             // tPencil
        case 16: return NSLocalizedString(@"3D Point Marker", nil);                        // t3Dpoint
        case 17: return NSLocalizedString(@"3D Sculpt / Cut (Delete, Return, or Tab)", nil);// t3DCut
        case 18: return NSLocalizedString(@"Rotate 3D Camera", nil);                       // tCamera3D
        case 19: return NSLocalizedString(@"2D Point Marker", nil);                        // t2DPoint
        case 20: return NSLocalizedString(@"Brush ROI", nil);                              // tPlain
        case 21: return NSLocalizedString(@"Bone Removal (click on bone)", nil);           // tBonesRemoval
        case 23: return NSLocalizedString(@"Repulsor ROI", nil);                           // tRepulsor
        case 25: return NSLocalizedString(@"ROI Selector", nil);                           // tROISelector
        case 26: return NSLocalizedString(@"Axis Measurement", nil);                       // tAxis
        case 27: return NSLocalizedString(@"Dynamic Angle", nil);                          // tDynAngle
        case 28: return NSLocalizedString(@"Curved Path ROI", nil);                        // tCurvedROI
        case 29: return NSLocalizedString(@"Perpendicular Lines (TA-GT)", nil);            // tTAGT
        case 30: return NSLocalizedString(@"Cardiothoracic Ratio", nil);                   // tCTR
        case 31: return NSLocalizedString(@"Bidirectional Measurement", nil);              // tBidirectional
        case 32: return NSLocalizedString(@"Cobb Angle", nil);                             // tCobbAngle
        case 33: return NSLocalizedString(@"Curved Line Measurement", nil);                // tCurvedLine
        default: return nil;
    }
}

+ (NSDictionary<NSString *, NSString *> *)iconToolTipMap
{
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = [@{
            // Orientation icons
            @"AxialSmall": @"Axial Orientation",
            @"Axial": @"Axial Orientation",
            @"CorSmall": @"Coronal Orientation",
            @"Cor": @"Coronal Orientation",
            @"SagSmall": @"Sagittal Orientation",
            @"Sag": @"Sagittal Orientation",
            @"SagSmallOpposite": @"Sagittal (Opposite) Orientation",
            @"SagOpposite": @"Sagittal (Opposite) Orientation",

            // Mouse & ROI tool icons
            @"WLWW": @"Window Level / Width (⌥ + drag)",
            @"Move": @"Pan / Move (⌘ + drag)",
            @"Zoom": @"Zoom (⇧ + drag)",
            @"Rotate": @"Rotate (⌘ + ⌥ + drag)",
            @"Stack": @"Stack / Scroll Through Slices",
            @"Length": @"Length Measurement",
            @"Rectangle": @"Rectangle ROI",
            @"Oval": @"Oval ROI",
            @"Angle": @"Angle Measurement",
            @"Text": @"Text Annotation",
            @"Arrow": @"Arrow Annotation",
            @"Opened Polygon": @"Open Polygon ROI",
            @"Closed Polygon": @"Closed Polygon ROI",
            @"Pencil": @"Pencil ROI",
            @"Point": @"Point Marker",
            @"Brush": @"Brush ROI",
            @"Repulsor": @"Repulsor ROI",
            @"ROISelector": @"ROI Selector",
            @"Axis": @"Axis Measurement",
            @"DynamicAngle": @"Dynamic Angle",
            @"PerpendicularLines": @"Perpendicular Lines (TA-GT)",
            @"CardiothoracicRatio": @"Cardiothoracic Ratio",
            @"Bidirectional": @"Bidirectional Measurement",
            @"CobbAngle": @"Cobb Angle",
            @"CurvedLine": @"Curved Line Measurement",
            @"curvedROI": @"Curved Path ROI",
            @"3DRotate": @"3D Rotate (around focal point)",
            @"3DRotateCamera": @"Rotate 3D Camera",
            @"3DCut": @"3D Sculpt / Cut (Delete, Return, or Tab)",
            @"bonesRemoval": @"Bone Removal (click on bone)",
            @"Cross": @"Move Crosshair Planes (Space to toggle)",

            // 3D Scissor State icons
            @"3DCutWrite": @"Save 3D Scissor State",
            @"3DCutRead": @"Load 3D Scissor State",
            @"smalltrash": @"Delete 3D Scissor State",

            // MPR / CPR view layout segments
            @"2DMPRnormalPosition": @"Standard Layout",
            @"2DMPRhorizontalPosition": @"Horizontal Split Layout",
            @"2DMPRverticalPosition": @"Vertical Split Layout",
            @"normalPosition": @"Standard Layout",
            @"horizontalPosition": @"Horizontal Split Layout",
            @"verticalPosition": @"Vertical Split Layout",

            // Custom toolbar icons
            @"Shutter": @"ROI Shutter — Black out outside selected rectangular ROI",
            @"Propagate": @"Propagate WL/WW, Zoom & Position Across Series",
            @"PropagateOn": @"Propagate WL/WW, Zoom & Position Across Series",
            @"PropagateSettings": @"Propagate WL/WW, Zoom & Position Across Series",
            @"PathAssistant": @"Path Assistant — Automatically trace centerline",
            @"3D": @"2D/3D Reconstruction Tools",
            @"Reconstruction": @"2D/3D Reconstruction Tools",
            @"WindowsTiling": @"Tile & Arrange Viewer Windows",
            @"SeriesPopup": @"Switch Active Series",
            @"Tiling1x1": @"1×1 Window Layout",
            @"Tiling1x2": @"1×2 Window Layout",
            @"Tiling2x1": @"2×1 Window Layout",
            @"Tiling2x2": @"2×2 Window Layout",

            // Standard toolbar items & dynamic state icons
            @"Play": @"Play / Browse Series",
            @"Pause": @"Pause Series Playback",
            @"Sync": @"Synchronize Slice Position Across Series",
            @"SyncLock": @"Unlock Synchronized Slice Position",
            @"MPRAxisShow": @"Hide MPR Crosshair Axes",
            @"MPRAxisHide": @"Show MPR Crosshair Axes",
            @"AxisShowHide": @"Show / Hide MPR Crosshair Axes",
            @"CPRAxisShowHide": @"Show / Hide Curved MPR Crosshair Axes",
            @"MPRMousePositionShow": @"Hide Synchronized 3D Cursor Position",
            @"MPRMousePositionHide": @"Show Synchronized 3D Cursor Position",
            @"MousePositionShowHide": @"Show / Hide Synchronized 3D Cursor Position",
            @"Reset": @"Reset View to Initial State",
            @"BestRendering": @"Render at Highest Quality",
            @"QTExport": @"Export Series as a Movie File",
            @"Mail": @"Email Selected Image or Series",
            @"ROIManager": @"Open ROI Manager",
            @"3DPresetsPanel": @"Open 3D Volume / MPR Panel",
            @"OrientationWidget": @"Show 3D Position & Orientation",
            @"Navigator": @"Open Series Navigator",
            @"Safari": @"Send Web Portal Link Notification",
            @"NSUserAccounts": @"Assign Selected Studies to a Web Portal User",
        } retain];
    });
    return map;
}

+ (nullable NSString *)toolTipForIconName:(nullable NSString *)iconName
{
    if (iconName.length == 0) return nil;
    NSDictionary<NSString *, NSString *> *map = [self iconToolTipMap];
    NSString *direct = map[iconName];
    if (direct) return NSLocalizedString(direct, nil);

    NSString *base = [iconName stringByDeletingPathExtension];
    if (base.length > 0 && ![base isEqualToString:iconName]) {
        NSString *byBase = map[base];
        if (byBase) return NSLocalizedString(byBase, nil);
    }
    return nil;
}

+ (NSString *)toolTipForToolbarItem:(NSToolbarItem *)item
{
    if (!item) return @"";

    // Dynamic state-aware icons take precedence so toggled states reflect their live action.
    NSString *imageName = item.image.name;
    NSString *imageBase = [imageName stringByDeletingPathExtension];
    if ([imageBase isEqualToString:@"Play"] ||
        [imageBase isEqualToString:@"Pause"] ||
        [imageBase isEqualToString:@"Sync"] ||
        [imageBase isEqualToString:@"SyncLock"] ||
        [imageBase isEqualToString:@"MPRAxisShow"] ||
        [imageBase isEqualToString:@"MPRAxisHide"] ||
        [imageBase isEqualToString:@"MPRMousePositionShow"] ||
        [imageBase isEqualToString:@"MPRMousePositionHide"]) {
        NSString *dynamicTip = [self toolTipForIconName:imageBase];
        if (dynamicTip.length > 0) {
            return dynamicTip;
        }
    }

    NSString *existing = item.toolTip;
    NSString *label = item.label ?: @"";

    // Use the controller's explicit tooltip when it is descriptive (not nil, empty, or identical to a short label).
    if (existing.length > 0 && ![existing isEqualToString:label]) {
        return existing;
    }

    // Look up a descriptive icon-specific tooltip by identifier or image name.
    NSString *byIdent = [self toolTipForIconName:item.itemIdentifier];
    if (byIdent.length > 0) {
        return byIdent;
    }
    NSString *byImg = [self toolTipForIconName:imageName];
    if (byImg.length > 0) {
        return byImg;
    }

    return existing.length > 0 ? existing : label;
}

+ (BOOL)viewSubtreeContainsMultiControlTooltips:(NSView *)view
{
    if (!view) return NO;
    if ([view isKindOfClass:[NSMatrix class]]) {
        NSMatrix *m = (NSMatrix *)view;
        if (m.cells.count > 1) return YES;
    } else if ([view isKindOfClass:[NSSegmentedControl class]]) {
        NSSegmentedControl *s = (NSSegmentedControl *)view;
        if (s.segmentCount > 1) return YES;
    }

    NSInteger buttonCount = 0;
    NSInteger popUpCount = 0;
    for (NSView *sub in view.subviews) {
        if ([sub isKindOfClass:[NSPopUpButton class]]) {
            popUpCount++;
        } else if ([sub isKindOfClass:[NSButton class]]) {
            buttonCount++;
        }
        if ([self viewSubtreeContainsMultiControlTooltips:sub]) {
            return YES;
        }
    }
    return (buttonCount > 1 || popUpCount > 1);
}

+ (BOOL)customViewHasOwnControlTooltips:(NSView *)view forIdentifier:(nullable NSString *)identifier
{
    if (!view) return NO;
    if ([identifier isEqualToString:@"Tools"] ||
        [identifier isEqualToString:@"tbTools"] ||
        [identifier isEqualToString:@"Orientation"] ||
        [identifier isEqualToString:@"OrientationsView"] ||
        [identifier isEqualToString:@"Patient"] ||
        [identifier isEqualToString:@"Series"] ||
        [identifier isEqualToString:@"ViewsPosition"] ||
        [identifier isEqualToString:@"tbViewsPosition"] ||
        [identifier isEqualToString:@"ScissorState"] ||
        [identifier isEqualToString:@"Subtraction"] ||
        [identifier isEqualToString:@"Annotations"] ||
        [identifier isEqualToString:@"WLWW"] ||
        [identifier isEqualToString:@"tbWLWW"]) {
        return YES;
    }
    return [self viewSubtreeContainsMultiControlTooltips:view];
}

+ (BOOL)matrixLooksLikeToolsMatrix:(NSMatrix *)matrix forIdentifier:(nullable NSString *)identifier
{
    if ([identifier isEqualToString:@"Tools"] || [identifier isEqualToString:@"tbTools"]) {
        return YES;
    }
    for (NSCell *c in matrix.cells) {
        NSImage *orig = objc_getAssociatedObject(c, &kHorosOriginalCellImageKey) ?: c.image;
        NSString *name = [orig.name stringByDeletingPathExtension];
        if ([name isEqualToString:@"WLWW"] ||
            [name isEqualToString:@"Move"] ||
            [name isEqualToString:@"Zoom"] ||
            [name isEqualToString:@"3DRotate"]) {
            return YES;
        }
    }
    return NO;
}

+ (void)applyIconSpecificTooltipsToSubtree:(NSView *)view
                             forIdentifier:(nullable NSString *)identifier
                              forceRefresh:(BOOL)forceRefresh
{
    if (!view) return;

    if ([view isKindOfClass:[NSMatrix class]]) {
        NSMatrix *matrix = (NSMatrix *)view;
        NSCell *proto = matrix.prototype;
        NSString *protoRole = [proto isKindOfClass:[NSButtonCell class]] ? [proto accessibilityRole] : nil;
        BOOL isRadioOrCheck = ([protoRole isEqualToString:NSAccessibilityRadioButtonRole] ||
                               [protoRole isEqualToString:NSAccessibilityCheckBoxRole]);

        if (isRadioOrCheck) {
            for (NSCell *cell in matrix.cells) {
                NSString *title = cell.title ?: @"";
                NSString *tip = nil;
                if ([title isEqualToString:@"Left Button"] || [title isEqualToString:NSLocalizedString(@"Left Button", nil)]) {
                    tip = NSLocalizedString(@"Assign tool to left mouse button", nil);
                } else if ([title isEqualToString:@"Right Button"] || [title isEqualToString:NSLocalizedString(@"Right Button", nil)]) {
                    tip = NSLocalizedString(@"Assign tool to right mouse button", nil);
                } else if ([identifier isEqualToString:@"Annotations"]) {
                    if ([title isEqualToString:@"None"] || [title isEqualToString:NSLocalizedString(@"None", nil)]) {
                        tip = NSLocalizedString(@"Hide all overlay annotations", nil);
                    } else if ([title isEqualToString:@"Basic"] || [title isEqualToString:NSLocalizedString(@"Basic", nil)]) {
                        tip = NSLocalizedString(@"Show basic patient and image annotations", nil);
                    } else if ([title isEqualToString:@"Graphic"] || [title isEqualToString:NSLocalizedString(@"Graphic", nil)]) {
                        tip = NSLocalizedString(@"Show graphics and ROIs only", nil);
                    } else if ([title isEqualToString:@"Full"] || [title isEqualToString:NSLocalizedString(@"Full", nil)]) {
                        tip = NSLocalizedString(@"Show full DICOM annotations", nil);
                    }
                }
                if (tip.length > 0) {
                    NSString *existing = [matrix toolTipForCell:cell];
                    if (forceRefresh || ![existing isEqualToString:tip]) {
                        [matrix setToolTip:tip forCell:cell];
                    }
                }
            }
        } else {
            BOOL isTools = [self matrixLooksLikeToolsMatrix:matrix forIdentifier:identifier];
            for (NSCell *cell in matrix.cells) {
                if (![cell isKindOfClass:[NSButtonCell class]]) continue;
                NSImage *orig = objc_getAssociatedObject(cell, &kHorosOriginalCellImageKey) ?: cell.image;
                NSString *tip = nil;
                if (isTools) {
                    tip = [self toolTipForToolMode:cell.tag];
                }
                if (tip.length == 0) {
                    tip = [self toolTipForIconName:orig.name];
                }
                if (tip.length == 0) {
                    tip = [matrix toolTipForCell:cell];
                }
                if (tip.length > 0) {
                    NSString *existing = [matrix toolTipForCell:cell];
                    if (forceRefresh || ![existing isEqualToString:tip]) {
                        [matrix setToolTip:tip forCell:cell];
                    }
                }
            }
        }
    } else if ([view isKindOfClass:[NSSegmentedControl class]]) {
        NSSegmentedControl *seg = (NSSegmentedControl *)view;
        NSArray<NSString *> *origNames = objc_getAssociatedObject(seg, &kHorosOriginalSegmentImageNamesKey);
        for (NSInteger i = 0; i < seg.segmentCount; i++) {
            NSString *origName = (i < (NSInteger)origNames.count) ? origNames[(NSUInteger)i] : [seg imageForSegment:i].name;
            NSString *tip = [self toolTipForIconName:origName];
            if (tip.length == 0) {
                NSString *segLabel = [seg labelForSegment:i];
                if (segLabel.length > 0) {
                    tip = segLabel;
                }
            }
            if (tip.length > 0) {
                NSString *existing = [seg toolTipForSegment:i];
                if (forceRefresh || ![existing isEqualToString:tip]) {
                    [seg setToolTip:tip forSegment:i];
                }
            }
        }
    } else if ([view isKindOfClass:[NSPopUpButton class]]) {
        NSPopUpButton *popUp = (NSPopUpButton *)view;
        NSString *tip = nil;
        if (([identifier isEqualToString:@"Tools"] || [identifier isEqualToString:@"tbTools"]) &&
            NSWidth(popUp.frame) <= 24.0) {
            tip = NSLocalizedString(@"Choose ROI Tool", nil);
        } else if ([identifier isEqualToString:@"Reconstruction"]) {
            tip = NSLocalizedString(@"2D/3D Reconstruction Tools", nil);
        } else if ([identifier isEqualToString:@"WindowsTiling"]) {
            tip = NSLocalizedString(@"Tile & Arrange Viewer Windows", nil);
        } else if ([identifier isEqualToString:@"SeriesPopup"]) {
            tip = NSLocalizedString(@"Switch Active Series", nil);
        }
        if (tip.length > 0 && (forceRefresh || ![popUp.toolTip isEqualToString:tip])) {
            popUp.toolTip = tip;
        }
    } else if ([view isKindOfClass:[NSButton class]]) {
        NSButton *btn = (NSButton *)view;
        NSImage *orig = objc_getAssociatedObject(btn, &kHorosOriginalCellImageKey) ?: btn.image;
        NSString *origBase = [orig.name stringByDeletingPathExtension];
        NSString *tip = nil;
        if ([identifier isEqualToString:@"Patient"]) {
            tip = (btn.tag < 0 || [origBase isEqualToString:@"Prev"])
                ? NSLocalizedString(@"Previous Patient", nil)
                : NSLocalizedString(@"Next Patient", nil);
        } else if ([identifier isEqualToString:@"Series"]) {
            tip = (btn.tag < 0 || [origBase isEqualToString:@"Prev"])
                ? NSLocalizedString(@"Previous Series (⌘←)", nil)
                : NSLocalizedString(@"Next Series (⌘→)", nil);
        } else {
            tip = [self toolTipForIconName:orig.name];
        }
        if (tip.length > 0 && (forceRefresh || ![btn.toolTip isEqualToString:tip])) {
            btn.toolTip = tip;
        }
    }

    // Assign per-dropdown tooltips inside the WL/WW + CLUT + Opacity cluster.
    if ([identifier isEqualToString:@"WLWW"] || [identifier isEqualToString:@"tbWLWW"]) {
        NSMutableArray<NSPopUpButton *> *popUps = [NSMutableArray array];
        for (NSView *sub in view.subviews) {
            if ([sub isKindOfClass:[NSPopUpButton class]]) {
                [popUps addObject:(NSPopUpButton *)sub];
            }
        }
        if (popUps.count == 3) {
            [popUps sortUsingComparator:^NSComparisonResult(NSView *a, NSView *b) {
                if (NSMinY(a.frame) > NSMinY(b.frame)) return NSOrderedAscending;
                if (NSMinY(a.frame) < NSMinY(b.frame)) return NSOrderedDescending;
                return NSOrderedSame;
            }];
            NSArray<NSString *> *tips = @[
                NSLocalizedString(@"Window Level / Window Width Preset", nil),
                NSLocalizedString(@"Color Lookup Table (CLUT)", nil),
                NSLocalizedString(@"Opacity Transfer Function", nil)
            ];
            for (NSUInteger i = 0; i < 3; i++) {
                if (forceRefresh || ![popUps[i].toolTip isEqualToString:tips[i]]) {
                    popUps[i].toolTip = tips[i];
                }
            }
        }
    }

    for (NSView *sub in view.subviews) {
        [self applyIconSpecificTooltipsToSubtree:sub forIdentifier:identifier forceRefresh:forceRefresh];
    }
}

+ (void)applyIconSpecificTooltipsToCustomView:(NSView *)view
                                forIdentifier:(nullable NSString *)identifier
                                 forceRefresh:(BOOL)forceRefresh
{
    if (!view) return;
    [self applyIconSpecificTooltipsToSubtree:view forIdentifier:identifier forceRefresh:forceRefresh];
    // Prevent a container-level tooltip on multi-icon views from overriding individual icon tooltips.
    if ([self customViewHasOwnControlTooltips:view forIdentifier:identifier] && view.toolTip.length > 0) {
        view.toolTip = nil;
    }
}

+ (void)refreshDynamicTooltipsInCustomView:(NSView *)view forIdentifier:(nullable NSString *)identifier
{
    if (!view) return;
    if ([identifier isEqualToString:@"Tools"] || [identifier isEqualToString:@"tbTools"]) {
        [self applyIconSpecificTooltipsToSubtree:view forIdentifier:identifier forceRefresh:NO];
    }
}

+ (void)refreshIconsInCustomView:(NSView *)view useLegacyIcons:(BOOL)useLegacy
{
    if (!view) return;

    if ([view isKindOfClass:[NSMatrix class]]) {
        NSMatrix *matrix = (NSMatrix *)view;
        for (NSCell *c in matrix.cells) {
            NSImage *orig = objc_getAssociatedObject(c, &kHorosOriginalCellImageKey);
            if (!orig) continue;
            if (useLegacy) {
                c.image = orig;
            } else {
                NSImage *lucide = [HorosLucideIcons iconForHorosIdentifier:orig.name size:17.0];
                c.image = lucide ?: orig;
            }
        }
        [matrix setNeedsDisplay:YES];
    } else if ([view isKindOfClass:[NSButton class]] && ![view isKindOfClass:[NSPopUpButton class]]) {
        NSButton *btn = (NSButton *)view;
        NSImage *orig = objc_getAssociatedObject(btn, &kHorosOriginalCellImageKey);
        if (orig) {
            if (useLegacy) {
                btn.image = orig;
            } else {
                NSImage *lucide = [HorosLucideIcons iconForHorosIdentifier:orig.name size:17.0];
                btn.image = lucide ?: orig;
            }
        }
    } else if ([view isKindOfClass:[NSPopUpButton class]]) {
        NSPopUpButton *popUp = (NSPopUpButton *)view;
        for (NSMenuItem *mi in popUp.itemArray) {
            NSImage *orig = objc_getAssociatedObject(mi, &kHorosOriginalMenuItemImageKey);
            if (!orig) continue;
            if (useLegacy) {
                mi.image = orig;
            } else {
                NSImage *lucide = [HorosLucideIcons iconForHorosIdentifier:orig.name size:18.0];
                mi.image = lucide ?: orig;
            }
        }
        [popUp setNeedsDisplay:YES];
    }

    for (NSView *sub in view.subviews) {
        [self refreshIconsInCustomView:sub useLegacyIcons:useLegacy];
    }
}

@end
