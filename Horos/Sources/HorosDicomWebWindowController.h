//
//  HorosDicomWebWindowController.h
//  Horos
//
//  DICOMweb QIDO-RS / WADO-RS / STOW-RS browser window.
//

#import <Cocoa/Cocoa.h>

@interface HorosDicomWebWindowController : NSWindowController <NSTableViewDataSource, NSTableViewDelegate>

+ (HorosDicomWebWindowController *)sharedController;
- (void)showDicomWebBrowser:(id)sender;

@end
