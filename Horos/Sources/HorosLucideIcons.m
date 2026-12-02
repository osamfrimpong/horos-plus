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

#import "HorosLucideIcons.h"
#import "HorosLucideIconData.h"
#import <string.h>

static const HorosLucideIconEntry *HorosFindLucideEntry(const char *name)
{
    if (!name || name[0] == '\0') return NULL;
    // Entries are sorted alphabetically in HorosLucideIconData.h
    size_t lo = 0;
    size_t hi = kHorosLucideIconCount;
    while (lo < hi) {
        size_t mid = lo + (hi - lo) / 2;
        int cmp = strcmp(kHorosLucideIcons[mid].name, name);
        if (cmp == 0) {
            return &kHorosLucideIcons[mid];
        } else if (cmp < 0) {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }
    // Linear fallback in case custom entries follow sorted Lucide entries
    for (size_t i = 0; i < kHorosLucideIconCount; i++) {
        if (strcmp(kHorosLucideIcons[i].name, name) == 0) {
            return &kHorosLucideIcons[i];
        }
    }
    return NULL;
}

static void HorosDrawLucideEntry(CGContextRef ctx,
                                 const HorosLucideIconEntry *entry,
                                 CGRect rect,
                                 CGFloat strokeWidth,
                                 NSColor *strokeColor)
{
    if (!ctx || !entry) return;

    CGContextSaveGState(ctx);

    CGFloat scaleX = rect.size.width / 24.0;
    CGFloat scaleY = rect.size.height / 24.0;
    CGFloat scale = MIN(scaleX, scaleY);
    CGFloat tx = rect.origin.x + (rect.size.width - 24.0 * scale) * 0.5;
    CGFloat ty = rect.origin.y + (rect.size.height - 24.0 * scale) * 0.5;

    CGContextTranslateCTM(ctx, tx, ty);
    CGContextScaleCTM(ctx, scale, scale);

    CGMutablePathRef path = CGPathCreateMutable();
    uint32_t opIdx = entry->opOffset;
    uint32_t opEnd = entry->opOffset + entry->opCount;
    uint32_t ptIdx = entry->ptOffset;

    while (opIdx < opEnd) {
        uint8_t op = kHorosLucideOps[opIdx++];
        switch (op) {
            case 0: { // MoveTo
                CGFloat x = kHorosLucidePts[ptIdx++];
                CGFloat y = kHorosLucidePts[ptIdx++];
                CGPathMoveToPoint(path, NULL, x, y);
                break;
            }
            case 1: { // LineTo
                CGFloat x = kHorosLucidePts[ptIdx++];
                CGFloat y = kHorosLucidePts[ptIdx++];
                CGPathAddLineToPoint(path, NULL, x, y);
                break;
            }
            case 2: { // CurveTo
                CGFloat c1x = kHorosLucidePts[ptIdx++];
                CGFloat c1y = kHorosLucidePts[ptIdx++];
                CGFloat c2x = kHorosLucidePts[ptIdx++];
                CGFloat c2y = kHorosLucidePts[ptIdx++];
                CGFloat x = kHorosLucidePts[ptIdx++];
                CGFloat y = kHorosLucidePts[ptIdx++];
                CGPathAddCurveToPoint(path, NULL, c1x, c1y, c2x, c2y, x, y);
                break;
            }
            case 3: { // Close
                CGPathCloseSubpath(path);
                break;
            }
            default:
                break;
        }
    }

    CGContextAddPath(ctx, path);
    CGContextSetStrokeColorWithColor(ctx, strokeColor.CGColor);
    CGContextSetLineWidth(ctx, strokeWidth);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextStrokePath(ctx);

    CGPathRelease(path);
    CGContextRestoreGState(ctx);
}

@implementation HorosLucideIcons

+ (NSCache<NSString *, NSImage *> *)imageCache
{
    static NSCache<NSString *, NSImage *> *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSCache alloc] init];
        cache.countLimit = 512;
    });
    return cache;
}

+ (nullable NSImage *)iconNamed:(NSString *)lucideName size:(CGFloat)pointSize
{
    return [self iconNamed:lucideName size:pointSize strokeWidth:1.75];
}

+ (nullable NSImage *)iconNamed:(NSString *)lucideName
                           size:(CGFloat)pointSize
                    strokeWidth:(CGFloat)strokeWidth
{
    if (lucideName.length == 0 || pointSize <= 0.0) return nil;

    NSString *cacheKey = [NSString stringWithFormat:@"%@@%.1f:%.2f", lucideName, pointSize, strokeWidth];
    NSImage *cached = [[self imageCache] objectForKey:cacheKey];
    if (cached) {
        return cached;
    }

    const HorosLucideIconEntry *entry = HorosFindLucideEntry(lucideName.UTF8String);
    if (!entry) return nil;

    NSSize imgSize = NSMakeSize(pointSize, pointSize);
    NSImage *image = [NSImage imageWithSize:imgSize flipped:YES drawingHandler:^BOOL(NSRect dstRect) {
        CGContextRef ctx = [[NSGraphicsContext currentContext] CGContext];
        HorosDrawLucideEntry(ctx, entry, dstRect, strokeWidth, [NSColor blackColor]);
        return YES;
    }];
    [image setTemplate:YES];

    if (image) {
        [[self imageCache] setObject:image forKey:cacheKey];
    }
    return image;
}

+ (nullable NSImage *)iconNamed:(NSString *)lucideName
                           size:(CGFloat)pointSize
                    strokeWidth:(CGFloat)strokeWidth
                          color:(nullable NSColor *)color
{
    if (!color) {
        return [self iconNamed:lucideName size:pointSize strokeWidth:strokeWidth];
    }
    if (lucideName.length == 0 || pointSize <= 0.0) return nil;

    const HorosLucideIconEntry *entry = HorosFindLucideEntry(lucideName.UTF8String);
    if (!entry) return nil;

    NSColor *drawColor = [[color copy] autorelease];
    NSSize imgSize = NSMakeSize(pointSize, pointSize);
    NSImage *image = [NSImage imageWithSize:imgSize flipped:YES drawingHandler:^BOOL(NSRect dstRect) {
        CGContextRef ctx = [[NSGraphicsContext currentContext] CGContext];
        HorosDrawLucideEntry(ctx, entry, dstRect, strokeWidth, drawColor);
        return YES;
    }];
    [image setTemplate:NO];
    return image;
}

+ (NSDictionary<NSString *, NSString *> *)horosToLucideMap
{
    static NSDictionary<NSString *, NSString *> *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = [@{
            // === Database Browser Toolbar ===
            @"Import.pdf": @"download",
            @"Import": @"download",
            @"Export.pdf": @"upload",
            @"Export.icns": @"upload",
            @"Export": @"upload",
            @"QTExport.pdf": @"film",
            @"QTExport.icns": @"film",
            @"QTExportVR.icns": @"film",
            @"Mail.icns": @"mail",
            @"QueryRetrieve.pdf": @"cloud-download",
            @"Send.pdf": @"send",
            @"Send.icns": @"send",
            @"Anonymizer.pdf": @"user-x",
            @"Burner.icns": @"disc-3",
            @"cd.icns": @"disc-3",
            @"XML.icns": @"code-xml",
            @"trash.icns": @"trash-2",
            @"windows.tif": @"layout-grid",
            @"Viewer.pdf": @"eye",
            @"Movie.pdf": @"clapperboard",
            @"Report.icns": @"file-text",
            @"ROIsAndKeys.tif": @"bookmark-check",
            @"Keys.tif": @"star",
            @"ROIs.tif": @"ruler",
            @"ExportROIAndKeyImages.tif": @"file-output",
            @"StartupDisk.tif": @"panel-left",
            @"Reset.pdf": @"rotate-ccw",
            @"Reset.tiff": @"rotate-ccw",
            @"Safari.tif": @"bell",
            @"NSUserAccounts": @"users",
            @"O2HMigrationAssistant.png": @"arrow-left-right",
            @"ExportText": @"file-text",
            @"Validator": @"shield-check",
            @"iChat.icns": @"share",

            // === 2D / 3D / MPR / VR / CPR / Endoscopy Viewer Toolbar ===
            @"DatabaseWindow.icns": @"database",
            @"Sync.pdf": @"link-2",
            @"Sync": @"link-2",
            @"SyncLock.pdf": @"lock",
            @"SyncLock": @"lock",
            @"Revert.tif": @"history",
            @"Revert.tiff": @"history",
            @"FlipVertical.pdf": @"flip-vertical-2",
            @"FlipHorizontal.pdf": @"flip-horizontal-2",
            @"FlipData.tif": @"arrow-up-down",
            @"ROIManager.pdf": @"list-checks",
            @"Print.tiff": @"printer",
            @"BestRendering.pdf": @"sparkles",
            @"Cropping.pdf": @"crop",
            @"Cropping.icns": @"crop",
            @"MIP.tif": @"box",
            @"3DPresetsPanel.tif": @"sliders-horizontal",
            @"SetPixelValue.pdf": @"wand-sparkles",
            @"Play": @"play",
            @"Play.pdf": @"play",
            @"Pause": @"pause",
            @"Pause.pdf": @"pause",
            @"Photos": @"image",
            @"iPhoto": @"image",
            @"iPhoto2": @"image",
            @"iPhoto.icns": @"image",
            @"SUV.tif": @"activity",
            @"GrowingRegion": @"scan",
            @"GrowingRegion.pdf": @"scan",
            @"CobbAngle": @"horos-cobb",
            @"CobbAngle.tif": @"horos-cobb",
            @"CobbAngle.pdf": @"horos-cobb",
            @"3DPosition": @"compass",
            @"OrientationWidget.tif": @"compass",
            @"OrientationWidget.tiff": @"compass",
            @"Navigator": @"navigation",
            @"Navigator.tif": @"navigation",
            @"Capture.icns": @"camera",
            @"FlyThru.pdf": @"route",
            @"FlyThru.tif": @"route",
            @"SRSettings.tif": @"settings-2",
            @"BSRSettings.tif": @"settings-2",
            @"ScissorState": @"scissors",
            @"Shading": @"sun",
            @"Perspective": @"orbit",
            @"Centerline": @"spline",
            @"PathAssistant": @"waypoints",
            @"Editing": @"pen-tool",
            @"add-large": @"plus",
            @"add-large.tif": @"plus",
            @"minus-large": @"minus",
            @"minus-large.tif": @"minus",
            @"sameHeightSplitView": @"rows-2",
            @"sameWidthSplitView": @"columns-2",
            @"sameSizeSplitView": @"layout-grid",
            @"turnSplitView": @"rotate-cw",
            @"Axial.tif": @"horos-axial",
            @"Axial": @"horos-axial",
            @"Cor.tif": @"horos-coronal",
            @"Sag.tif": @"horos-sagittal",
            @"SagOpposite.tif": @"horos-sagittal",

            // === Mouse & ROI Tools (Viewer.xib / imageForROI: / MPR / VR / CPR) ===
            @"WLWW": @"contrast",
            @"WLWW.pdf": @"contrast",
            @"Move": @"move",
            @"Move.pdf": @"move",
            @"Zoom": @"zoom-in",
            @"Zoom.pdf": @"zoom-in",
            @"Rotate": @"rotate-cw",
            @"Rotate.pdf": @"rotate-cw",
            @"Stack": @"layers",
            @"Stack.pdf": @"layers",
            @"Length": @"ruler",
            @"Length.pdf": @"ruler",
            @"Angle": @"horos-angle",
            @"Angle.pdf": @"horos-angle",
            @"Rectangle": @"square",
            @"Rectangle.pdf": @"square",
            @"Oval": @"circle",
            @"Oval.pdf": @"circle",
            @"Text": @"type",
            @"Text.pdf": @"type",
            @"Arrow": @"arrow-up-right",
            @"Arrow.pdf": @"arrow-up-right",
            @"Opened Polygon": @"spline",
            @"Closed Polygon": @"pentagon",
            @"Pencil": @"pencil",
            @"Point": @"crosshair",
            @"Brush": @"paintbrush",
            @"Repulsor": @"circle-dot",
            @"ROISelector": @"mouse-pointer-2",
            @"Axis": @"axis-3d",
            @"DynamicAngle": @"drafting-compass",
            @"PerpendicularLines": @"plus",
            @"CardiothoracicRatio": @"heart-pulse",
            @"Bidirectional": @"move",
            @"CurvedLine": @"spline",
            @"3DRotate": @"orbit",
            @"3DRotate.pdf": @"orbit",
            @"Camera": @"camera",
            @"Scissors": @"scissors",
            @"Cross": @"crosshair",

            // === Custom Toolbar Control Icons ===
            @"Prev": @"chevron-left",
            @"Next": @"chevron-right",
            @"3D": @"boxes",
            @"Propagate": @"copy-check",
            @"PropagateOn": @"copy-check",
            @"PropagateSettings": @"copy-check",
            @"Shutter": @"aperture",
            @"AxialSmall": @"horos-axial",
            @"CorSmall": @"horos-coronal",
            @"SagSmall": @"horos-sagittal",
            @"Tiling1x1": @"square",
            @"Tiling1x2": @"columns-2",
            @"Tiling2x1": @"rows-2",
            @"Tiling2x2": @"layout-grid",
        } retain];
    });
    return map;
}

+ (nullable NSString *)lucideNameForHorosIdentifier:(nullable NSString *)identifierOrImageName
{
    if (identifierOrImageName.length == 0) return nil;
    NSDictionary<NSString *, NSString *> *map = [self horosToLucideMap];
    NSString *direct = map[identifierOrImageName];
    if (direct) return direct;

    // Also try stripping file extensions (.pdf, .tif, .tiff, .icns, .png)
    NSString *base = [identifierOrImageName stringByDeletingPathExtension];
    if (base.length > 0 && ![base isEqualToString:identifierOrImageName]) {
        NSString *byBase = map[base];
        if (byBase) return byBase;
    }
    return nil;
}

+ (nullable NSImage *)iconForHorosIdentifier:(nullable NSString *)identifierOrImageName
                                        size:(CGFloat)pointSize
{
    NSString *lucideName = [self lucideNameForHorosIdentifier:identifierOrImageName];
    if (!lucideName) return nil;
    return [self iconNamed:lucideName size:pointSize];
}

@end
