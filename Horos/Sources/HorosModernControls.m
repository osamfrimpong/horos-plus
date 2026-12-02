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
static char kHorosCustomViewModernizedKey;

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
    if (self.iconOnlyMode) {
        // Zero background, zero rounded corners for icon-only popups (2D/3D, Windows, Series, ROI chevron).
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
    if (self.iconOnlyMode) {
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

    CGFloat chevronSpace = 14.0;
    CGFloat padLeft = 3.0;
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
        NSRect chevRect = NSMakeRect(NSMaxX(cellFrame) - 12.0,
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
    if (self.iconOnlyMode) {
        // Handled in drawTitleWithFrame so icon + micro-chevron compose cleanly without duplication.
        return;
    }
}

- (void)drawIconOnlyInFrame:(NSRect)cellFrame inView:(NSView *)controlView
{
    NSImage *image = self.image;
    if (!image && self.selectedItem) {
        image = self.selectedItem.image;
    }
    if (!image && self.menu.numberOfItems > 0) {
        image = [self.menu itemAtIndex:0].image;
    }

    BOOL isEnabled = self.isEnabled;
    BOOL isHighlighted = self.isHighlighted;
    CGFloat alpha = isEnabled ? (isHighlighted ? 0.65 : 1.0) : 0.4;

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
    CGFloat minWidth = self.showsLabel ? 42.0 : 30.0;
    CGFloat maxWidth = 88.0;
    CGFloat width = minWidth;

    if (self.showsLabel && self.labelText.length > 0) {
        NSFont *font = [NSFont systemFontOfSize:9.5 weight:NSFontWeightMedium];
        NSSize textSize = [self.labelText sizeWithAttributes:@{ NSFontAttributeName: font }];
        width = MAX(minWidth, MIN(maxWidth, ceil(textSize.width) + 10.0));
    }

    CGFloat height = self.showsLabel ? 46.0 : 32.0;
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

+ (void)installFlatPopUpCellOnPopUp:(NSPopUpButton *)popUp iconOnly:(BOOL)iconOnly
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
        ((HorosFlatPopUpButtonCell *)popUp.cell).iconOnlyMode = iconOnly;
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
    flat.menu = oldCell.menu;
    flat.target = oldCell.target;
    flat.action = oldCell.action;
    flat.tag = oldCell.tag;
    flat.enabled = oldCell.isEnabled;
    flat.usesItemFromMenu = oldCell.usesItemFromMenu;
    flat.autoenablesItems = oldCell.autoenablesItems;
    flat.altersStateOfSelectedItem = oldCell.altersStateOfSelectedItem;
    flat.preferredEdge = oldCell.preferredEdge;
    flat.arrowPosition = iconOnly ? NSPopUpNoArrow : NSPopUpArrowAtBottom;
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
        BOOL isIconOnly = NO;
        if ([identifier isEqualToString:@"Reconstruction"] ||
            [identifier isEqualToString:@"WindowsTiling"] ||
            [identifier isEqualToString:@"SeriesPopup"]) {
            isIconOnly = YES;
        } else if (NSWidth(popUp.frame) <= 24.0) {
            // Compact chevron trigger like popupRoi next to toolsMatrix
            isIconOnly = YES;
        } else if (popUp.pullsDown && popUp.numberOfItems > 0 && [popUp itemAtIndex:0].title.length == 0 && [popUp itemAtIndex:0].image != nil) {
            isIconOnly = YES;
        }
        [self installFlatPopUpCellOnPopUp:popUp iconOnly:isIconOnly];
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

+ (void)modernizeToolbarCustomView:(NSView *)view forIdentifier:(nullable NSString *)identifier
{
    if (!view) return;
    [self modernizeViewSubtree:view forIdentifier:identifier];
    objc_setAssociatedObject(view, &kHorosCustomViewModernizedKey, @(YES), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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
