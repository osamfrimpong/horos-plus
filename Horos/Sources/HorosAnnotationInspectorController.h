//
//  HorosAnnotationInspectorController.h
//  Horos
//
//  Structured Annotation Inspector panel with live measurements, visibility toggle, delete, and JSON export.
//

#import <Cocoa/Cocoa.h>

@class ViewerController;

@interface HorosAnnotationInspectorController : NSWindowController <NSTableViewDataSource, NSTableViewDelegate>

+ (HorosAnnotationInspectorController *)sharedInspector;
- (void)showInspectorForViewer:(ViewerController *)viewer;
- (void)reloadAnnotations;

@end
