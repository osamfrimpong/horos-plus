//
//  HorosViewerMode.m
//  Horos
//
//  Clinical vs. Research viewer mode toggle and single-key tool shortcuts.
//

#import "HorosViewerMode.h"

NSString * const HorosViewerModeDidChangeNotification = @"HorosViewerModeDidChangeNotification";
static NSString * const kHorosViewerModeKey = @"HorosViewerMode";

@implementation HorosViewerMode

+ (HorosViewerModeType)currentMode
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:kHorosViewerModeKey] == nil)
        return HorosViewerModeResearch;
    NSInteger val = [defaults integerForKey:kHorosViewerModeKey];
    return (val == HorosViewerModeClinical) ? HorosViewerModeClinical : HorosViewerModeResearch;
}

+ (void)setCurrentMode:(HorosViewerModeType)mode
{
    [[NSUserDefaults standardUserDefaults] setInteger:mode forKey:kHorosViewerModeKey];
    [[NSNotificationCenter defaultCenter] postNotificationName:HorosViewerModeDidChangeNotification object:nil];
}

+ (BOOL)isClinicalMode
{
    return [self currentMode] == HorosViewerModeClinical;
}

+ (BOOL)isResearchMode
{
    return [self currentMode] == HorosViewerModeResearch;
}

+ (BOOL)isToolAvailableInCurrentMode:(ToolMode)tool
{
    if ([self isResearchMode])
        return YES;

    switch (tool)
    {
        case tWL:
        case tTranslate:
        case tZoom:
        case tRotate:
        case tNext:
        case tCross:
        case tMesure:
        case tROI:
        case tOval:
        case tAngle:
        case tText:
        case tArrow:
        case t2DPoint:
        case tCTR:
        case tBidirectional:
        case tCurvedLine:
            return YES;
        default:
            return NO;
    }
}

+ (void)applyCurrentModeToROIToolMenu:(NSMenu *)menu
{
    if (!menu)
        return;

    for (NSMenuItem *item in [menu itemArray])
    {
        if (item.isSeparatorItem)
            continue;
        NSInteger tag = item.tag;
        if (tag >= 0)
            item.hidden = ![self isToolAvailableInCurrentMode:(ToolMode)tag];
    }
}

+ (BOOL)toolModeForSingleKeyShortcut:(NSString *)key toolOut:(ToolMode *)toolOut
{
    if (!key.length || key.length != 1)
        return NO;

    NSString *lower = [key lowercaseString];
    ToolMode mapped = tWL;
    BOOL found = YES;

    if ([lower isEqualToString:@"w"])      mapped = tWL;
    else if ([lower isEqualToString:@"p"]) mapped = tTranslate;
    else if ([lower isEqualToString:@"z"]) mapped = tZoom;
    else if ([lower isEqualToString:@"s"]) mapped = tNext;
    else if ([lower isEqualToString:@"l"]) mapped = tMesure;
    else if ([lower isEqualToString:@"b"]) mapped = tBidirectional;
    else if ([lower isEqualToString:@"e"]) mapped = tOval;
    else if ([lower isEqualToString:@"a"]) mapped = tAngle;
    else if ([lower isEqualToString:@"r"]) mapped = tCTR;
    else if ([lower isEqualToString:@"d"]) mapped = tCurvedLine;
    else if ([lower isEqualToString:@"c"]) mapped = tCobbAngle;
    else found = NO;

    if (!found || ![self isToolAvailableInCurrentMode:mapped])
        return NO;

    if (toolOut)
        *toolOut = mapped;
    return YES;
}

@end
