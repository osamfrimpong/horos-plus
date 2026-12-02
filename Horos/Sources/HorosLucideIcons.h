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
 * Zero-dependency CoreGraphics vector icon engine backed by official Lucide Icons
 * (ISC license) plus matching 24x24 clinical anatomical plane glyphs.
 *
 * All template images render at infinite Retina resolution and automatically adapt
 * to Dark Workstation, Light Clinical, disabled, hover, and accent states.
 */
@interface HorosLucideIcons : NSObject

/// Renders a crisp template NSImage for a Lucide icon name (e.g. @"database", @"contrast").
+ (nullable NSImage *)iconNamed:(NSString *)lucideName
                           size:(CGFloat)pointSize
                    strokeWidth:(CGFloat)strokeWidth;

/// Convenience using default Lucide stroke weight (1.75 on a 24x24 grid).
+ (nullable NSImage *)iconNamed:(NSString *)lucideName size:(CGFloat)pointSize;

/// Renders a Lucide icon pre-tinted with an explicit color (non-template) when needed.
+ (nullable NSImage *)iconNamed:(NSString *)lucideName
                           size:(CGFloat)pointSize
                    strokeWidth:(CGFloat)strokeWidth
                          color:(nullable NSColor *)color;

/// Resolves a Horos toolbar item identifier, resource image name, or ROI tool name
/// to its corresponding Lucide icon name, or nil if unmapped.
+ (nullable NSString *)lucideNameForHorosIdentifier:(nullable NSString *)identifierOrImageName;

/// Returns a crisp template Lucide NSImage for a Horos toolbar identifier or icon name.
+ (nullable NSImage *)iconForHorosIdentifier:(nullable NSString *)identifierOrImageName
                                        size:(CGFloat)pointSize;

@end

NS_ASSUME_NONNULL_END
