//
//  HorosAISegmentationController.h
//  Horos
//
//  MONAI / DICOM-SEG AI Segmentation sidecar client, DICOM-SEG overlay loader,
//  and local HU threshold segmentation panel.
//

#import <Cocoa/Cocoa.h>

@class ViewerController;

@interface HorosAISegmentationController : NSWindowController

+ (HorosAISegmentationController *)sharedController;
- (void)showPanelForViewer:(ViewerController *)viewer;
- (NSUInteger)loadDICOMSEGFileAtPath:(NSString *)segPath
                          intoViewer:(ViewerController *)viewer
                           labelName:(NSString *)labelName;

@end
