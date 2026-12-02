//
//  HorosQuickOpenAndExport.h
//  Horos
//
//  View Without Importing (zero-copy ephemeral preview) and Portable DICOM ZIP Export.
//

#import <Cocoa/Cocoa.h>

@class BrowserController;
@class ViewerController;

@interface HorosQuickOpenAndExport : NSObject

+ (void)cleanupStalePreviewSessions;

// View Without Importing (DICOM files, folder, ZIP, or PNG/JPG X-rays)
+ (void)presentViewWithoutImportingPanelFromWindow:(NSWindow *)parentWindow;
+ (void)openPathsWithoutImporting:(NSArray *)paths;

// Portable DICOM ZIP Export
+ (void)exportPortableDICOMZipForBrowser:(BrowserController *)browser;
+ (void)exportPortableDICOMZipForViewer:(ViewerController *)viewer;
+ (BOOL)writePortableDICOMZipFromImages:(NSArray *)dicomImages
                          toDestination:(NSString *)zipPath
                                  error:(NSError **)errorOut;

@end
