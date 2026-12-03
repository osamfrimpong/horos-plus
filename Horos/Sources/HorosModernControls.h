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

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/**
 * Borderless, zero-background, zero-rounded-corner button cell for NSMatrix and NSButton
 * tool controls (e.g., 2D mouse tools, orientation planes, propagate, prev/next).
 *
 * Renders a crisp template Lucide icon with clean accent tint and a sharp 2px
 * bottom indicator line when selected — never draws a pill, capsule, or rounded box.
 */
@interface HorosFlatToolButtonCell : NSButtonCell
@property (nonatomic, assign) BOOL showsActiveUnderline;
@end

/**
 * Clean, flat, minimal dropdown cell for compact toolbar popups (WL/WW, CLUT, Opacity,
 * Thick Slab Mode, Filters, etc.). Eliminates chunky Aqua/Liquid Glass bezels and
 * rounded corners in favor of crisp typography and a Lucide chevron.
 */
@interface HorosFlatPopUpButtonCell : NSPopUpButtonCell
@property (nonatomic, assign) BOOL iconOnlyMode;
@property (nonatomic, assign) BOOL chevronOnlyMode;
@end

/**
 * Borderless, zero-background, zero-rounded-corner icon button used for every standard
 * item in HorosModernToolbarView.
 *
 * Displays a crisp Lucide vector icon (or plugin icon) and optional micro-label below,
 * with clean icon/text brightening and a sharp 2px bottom hairline on hover/active.
 */
@interface HorosToolbarIconButton : NSView

@property (nonatomic, retain, nullable) NSImage *iconImage;
@property (nonatomic, copy, nullable) NSString *labelText;
@property (nonatomic, assign) BOOL showsLabel;
@property (nonatomic, assign, getter=isEnabled) BOOL enabled;
@property (nonatomic, assign, getter=isActive) BOOL active;
@property (nonatomic, assign) CGFloat iconPointSize;
@property (nonatomic, assign, nullable) NSToolbarItem *representedToolbarItem;
@property (nonatomic, assign, nullable) id clickTarget;
@property (nonatomic, assign, nullable) SEL clickAction;

- (NSSize)idealSize;

@end

/**
 * Modernizes legacy XIB custom toolbar views (toolsView, WLWWView, FusionView,
 * orientationView, patientView, ReconstructionView, propagateSettingsView,
 * shutterView, windowsTiling, seriesPopupView, speedView, annotations, etc.)
 * with flat borderless Lucide icons, crisp typography, and zero rounded pill chrome.
 */
@interface HorosModernControls : NSObject

/// Applies flat modern styling and Lucide icons to a custom toolbar item view subtree.
+ (void)modernizeToolbarCustomView:(NSView *)view forIdentifier:(nullable NSString *)identifier;

/// Resolves the best modern Lucide icon for a toolbar item, falling back cleanly
/// to a properly sized plugin/original image when no Lucide mapping exists.
+ (nullable NSImage *)modernIconForToolbarItem:(NSToolbarItem *)item
                                     pointSize:(CGFloat)pointSize
                               useLegacyIcons:(BOOL)useLegacy;

/// Refreshes Lucide icons inside a custom toolbar view (e.g., when switching icon modes).
+ (void)refreshIconsInCustomView:(NSView *)view useLegacyIcons:(BOOL)useLegacy;

/// Returns an icon-specific tooltip for a Horos ToolMode tag (see DCMView.h).
+ (nullable NSString *)toolTipForToolMode:(NSInteger)toolMode;

/// Returns an icon-specific tooltip for a Horos icon or toolbar identifier name.
+ (nullable NSString *)toolTipForIconName:(nullable NSString *)iconName;

/// Resolves the most specific tooltip for a standard NSToolbarItem (accounting for
/// dynamic icon states like Play/Pause, Sync/SyncLock, and missing controller tooltips).
+ (NSString *)toolTipForToolbarItem:(NSToolbarItem *)item;

/// Returns YES if the custom toolbar view hosts subcontrols with individual per-icon
/// tooltips (e.g., Tools matrix, Orientation matrix, Prev/Next buttons, View layouts)
/// so outer toolbar wrappers must not shadow them with a generic group tooltip.
+ (BOOL)customViewHasOwnControlTooltips:(NSView *)view forIdentifier:(nullable NSString *)identifier;

/// Refreshes dynamic per-icon tooltips inside a custom toolbar view (e.g., after an ROI tool switch).
+ (void)refreshDynamicTooltipsInCustomView:(NSView *)view forIdentifier:(nullable NSString *)identifier;

@end

NS_ASSUME_NONNULL_END
