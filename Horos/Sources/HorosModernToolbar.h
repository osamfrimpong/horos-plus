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
 * Custom zero-dependency flat modern AppKit toolbar view that replaces macOS 27's
 * Liquid Glass pill/capsule NSToolbar chrome while staying 100% backed by Horos's
 * existing NSToolbar delegates, items, custom views, plugins, and customization sheets.
 *
 * Visual principles:
 * - Zero background boxes and zero rounded corners on toolbar icons.
 * - Authentic Lucide vector icons across every tool and action.
 * - Crisp hairline group separators, uniform baseline-aligned micro-labels,
 *   and responsive borderless overflow menu.
 */
@interface HorosModernToolbarView : NSView

@property (nonatomic, assign, nullable) NSToolbar *backingToolbar;
@property (nonatomic, assign) BOOL showsLabels;
@property (nonatomic, assign) BOOL useLegacyIcons;
@property (nonatomic, assign) CGFloat topContentInset;

/// Rebuilds the toolbar slots from the backing NSToolbar's current items.
- (void)reloadItems;

/// Refreshes icons, labels, tooltips, and enabled/selected states without rebuilding views.
- (void)syncItemStates;

/// Detaches all custom NSToolbarItem views cleanly (e.g., before running native customization).
- (void)detachCustomItemViews;

/// Computes the ideal bar height given current items and label mode.
- (CGFloat)preferredBarHeight;

@end

/**
 * Per-window host that hides macOS 27's native pill NSToolbar visually while keeping
 * window.toolbar intact for delegate/plugin compatibility, and mounts HorosModernToolbarView
 * either inside ToolBarNSWindow.contentView or as an NSTitlebarAccessoryViewController.
 */
@interface HorosModernToolbarHost : NSObject

+ (nullable HorosModernToolbarHost *)hostForWindow:(NSWindow *)window;

/// Installs or refreshes the modern flat toolbar host on a window that has an NSToolbar.
+ (nullable HorosModernToolbarHost *)installOnWindow:(NSWindow *)window;

/// Removes the modern toolbar host from a window cleanly.
+ (void)removeFromWindow:(NSWindow *)window;

/// Refreshes icons/theme across all hosted windows.
+ (void)refreshAllHostsWithLegacyIcons:(BOOL)useLegacy;

@property (nonatomic, readonly, nullable) HorosModernToolbarView *toolbarView;
@property (nonatomic, readonly, assign, nullable) NSToolbar *backingToolbar;

- (void)reloadItems;
- (void)validateAndSyncItems;
- (void)refreshAppearanceAndIcons:(BOOL)useLegacy;
- (void)updateBarHeight;
- (void)beginCustomizationSheet;

@end

NS_ASSUME_NONNULL_END
