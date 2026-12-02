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

typedef NS_ENUM(NSInteger, HorosUIAppearanceMode) {
    HorosUIAppearanceModeSystem = 0,
    HorosUIAppearanceModeDark = 1,
    HorosUIAppearanceModeLight = 2
};

extern NSString * const HorosUIAppearanceModeDefaultsKey;
extern NSString * const HorosUIUseLegacyToolbarIconsDefaultsKey;
extern NSString * const HorosUIThemeDidChangeNotification;

/// Minimal corner radius used across modernized Horos UI controls and cards.
extern const CGFloat HorosUICornerRadius;
/// Zero corner radius for full-bleed lists, panels, and split surfaces.
extern const CGFloat HorosUISharpCornerRadius;

/**
 * Centralized UI modernization engine for Horos.
 *
 * Applies a modern, clean, minimal-border-radius design language across
 * all windows, toolbars, controls, tables, and custom panels while preserving
 * compatibility with macOS 12 through macOS 27 and third-party plugins.
 */
@interface HorosUITheme : NSObject <NSMenuItemValidation>

+ (instancetype)sharedTheme;

/// Installs app-wide window, sheet, and toolbar observers and applies the saved appearance.
+ (void)install;

/// Current user-selected appearance mode (System, Dark Workstation, Light Clinical).
@property (nonatomic, assign) HorosUIAppearanceMode appearanceMode;

/// Whether to show classic raster/PDF toolbar icons instead of modern monochrome SF Symbols.
@property (nonatomic, assign) BOOL useLegacyToolbarIcons;

/// Applies modern chrome, toolbar style, and minimal-radius control styling to a window.
+ (void)applyToWindow:(NSWindow *)window;

/// Recursively modernizes controls, boxes, tables, and split views inside a view subtree.
+ (void)applyToViewHierarchy:(NSView *)rootView;

/// Styles a single toolbar item (modern SF Symbol when appropriate, plus clean control styling).
+ (void)styleToolbarItem:(NSToolbarItem *)item;

/// Returns a clean monochrome SF Symbol image for a known Horos toolbar identifier or icon name,
/// or nil if no modern symbol mapping exists (or legacy icons are enabled).
+ (nullable NSImage *)modernSymbolForIdentifierOrName:(nullable NSString *)name;

/// Builds a crisp SF Symbol NSImage configured for Horos toolbars or compact UI buttons.
+ (nullable NSImage *)symbolImageNamed:(NSString *)symbolName pointSize:(CGFloat)pointSize weight:(NSFontWeight)weight;

/// Installs the View > Appearance submenu into the application's main menu bar.
+ (void)installAppearanceMenuInMainMenu;

/// Refreshes appearance and restyles all currently open windows.
+ (void)refreshAllWindows;

@end

NS_ASSUME_NONNULL_END
