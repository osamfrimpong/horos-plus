//
//  HorosHangingProtocols.h
//  Horos
//
//  Rule-based Hanging Protocols engine and X-ray/modality WL/WW presets.
//

#import <Cocoa/Cocoa.h>

@class ViewerController;

@interface HorosHangingProtocolRule : NSObject
@property (nonatomic, copy) NSString *ruleID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) NSInteger priority;
@property (nonatomic, copy) NSArray *requiredModalities;
@property (nonatomic, copy) NSArray *studyDescriptionIncludes;
@property (nonatomic, assign) NSUInteger minimumSeries;
@property (nonatomic, assign) BOOL requires8Bit;
@property (nonatomic, copy) NSString *preferredLayout;
@property (nonatomic, assign) BOOL hasWindowLevel;
@property (nonatomic, assign) float windowCenter;
@property (nonatomic, assign) float windowWidth;
@property (nonatomic, copy) NSString *windowPresetName;
@end

@interface HorosHangingProtocols : NSObject

+ (BOOL)isEnabled;
+ (void)setEnabled:(BOOL)enabled;
+ (void)ensureDefaultPresetsRegistered;
+ (NSArray *)defaultProtocols;
+ (HorosHangingProtocolRule *)selectProtocolForModalities:(NSArray *)modalities
                                         studyDescription:(NSString *)studyDescription
                                              seriesCount:(NSUInteger)seriesCount
                                                   is8Bit:(BOOL)is8Bit;
+ (HorosHangingProtocolRule *)applyBestProtocolToViewer:(ViewerController *)viewer;

@end
