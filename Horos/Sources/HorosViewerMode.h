//
//  HorosViewerMode.h
//  Horos
//
//  Clinical vs. Research viewer mode toggle and single-key tool shortcuts.
//

#import <Cocoa/Cocoa.h>
#import "DCMView.h"

typedef NS_ENUM(NSInteger, HorosViewerModeType) {
    HorosViewerModeClinical = 0,
    HorosViewerModeResearch = 1,
};

extern NSString * const HorosViewerModeDidChangeNotification;

@interface HorosViewerMode : NSObject

+ (HorosViewerModeType)currentMode;
+ (void)setCurrentMode:(HorosViewerModeType)mode;
+ (BOOL)isClinicalMode;
+ (BOOL)isResearchMode;
+ (BOOL)isToolAvailableInCurrentMode:(ToolMode)tool;
+ (void)applyCurrentModeToROIToolMenu:(NSMenu *)menu;
+ (BOOL)toolModeForSingleKeyShortcut:(NSString *)key toolOut:(ToolMode *)toolOut;

@end
