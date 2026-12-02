//
//  HorosPlusFeatures.h
//  Horos
//
//  Menu installation and action routing for Horos+ clinical & research features.
//

#import <Cocoa/Cocoa.h>

@interface HorosPlusFeatures : NSObject <NSMenuItemValidation>

+ (HorosPlusFeatures *)sharedInstance;
+ (void)installMenusAndInitialize;

@end
