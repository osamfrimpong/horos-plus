//
//  HorosPlusFeatures.m
//  Horos
//
//  Menu installation and action routing for Horos+ clinical & research features.
//

#import "HorosPlusFeatures.h"
#import "HorosHangingProtocols.h"
#import "HorosViewerMode.h"
#import "HorosQuickOpenAndExport.h"
#import "HorosAnnotationInspectorController.h"
#import "HorosDicomWebWindowController.h"
#import "HorosAISegmentationController.h"
#import "HorosViewerInspectorController.h"
#import "BrowserController.h"
#import "ViewerController.h"
#import "ROI.h"

@interface HorosPlusFeatures ()
@property (nonatomic, assign) BOOL menusInstalled;
@end

@implementation HorosPlusFeatures

static HorosPlusFeatures *gSharedFeatures = nil;

+ (HorosPlusFeatures *)sharedInstance
{
    if (!gSharedFeatures)
        gSharedFeatures = [[HorosPlusFeatures alloc] init];
    return gSharedFeatures;
}

+ (void)installMenusAndInitialize
{
    [HorosHangingProtocols ensureDefaultPresetsRegistered];
    [HorosQuickOpenAndExport cleanupStalePreviewSessions];

    HorosPlusFeatures *mgr = [self sharedInstance];
    if (mgr.menusInstalled)
        return;

    NSMenu *mainMenu = [NSApp mainMenu];
    if (!mainMenu)
        return;

    // Locate top-level File, 2D Viewer, and ROI menus
    NSMenu *fileMenu = nil;
    NSMenu *viewerMenu = nil;
    NSMenu *roiMenu = nil;

    for (NSMenuItem *top in [mainMenu itemArray])
    {
        NSString *t = top.title ?: @"";
        if (!fileMenu && ([t isEqualToString:@"File"] || [t isEqualToString:NSLocalizedString(@"File", nil)] || [t isEqualToString:@"ファイル"]))
            fileMenu = top.submenu;
        else if (!viewerMenu && ([t isEqualToString:@"2D Viewer"] || [t isEqualToString:NSLocalizedString(@"2D Viewer", nil)] || [t isEqualToString:@"View"]))
            viewerMenu = top.submenu;
        else if (!roiMenu && ([t isEqualToString:@"ROI"] || [t isEqualToString:NSLocalizedString(@"ROI", nil)]))
            roiMenu = top.submenu;
    }

    // 1. File menu additions: View Without Importing, Export Portable DICOM ZIP, DICOMweb Server
    if (fileMenu)
    {
        for (NSMenuItem *item in [fileMenu itemArray])
        {
            if (item.hasSubmenu)
            {
                NSString *subTitle = item.title ?: @"";
                if ([subTitle isEqualToString:@"Import"] || [subTitle isEqualToString:@"インポート"])
                {
                    NSMenuItem *quickViewItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"View Without Importing...", nil)
                                                                            action:@selector(viewWithoutImporting:)
                                                                     keyEquivalent:@"o"] autorelease];
                    quickViewItem.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagOption;
                    quickViewItem.target = mgr;
                    [item.submenu addItem:[NSMenuItem separatorItem]];
                    [item.submenu addItem:quickViewItem];
                }
                else if ([subTitle isEqualToString:@"Export"] || [subTitle isEqualToString:@"エクスポート"])
                {
                    NSMenuItem *zipItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Export Portable DICOM ZIP...", nil)
                                                                      action:@selector(exportPortableDICOMZip:)
                                                               keyEquivalent:@""] autorelease];
                    zipItem.target = mgr;
                    [item.submenu addItem:[NSMenuItem separatorItem]];
                    [item.submenu addItem:zipItem];
                }
            }
        }

        [fileMenu addItem:[NSMenuItem separatorItem]];
        NSMenuItem *dicomWebItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"DICOMweb Server (QIDO/WADO/STOW)...", nil)
                                                               action:@selector(openDicomWebServer:)
                                                        keyEquivalent:@""] autorelease];
        dicomWebItem.target = mgr;
        [fileMenu addItem:dicomWebItem];
    }

    // 2. ROI menu additions: Annotation Inspector, AI Segmentation, Curved Line Style
    if (roiMenu)
    {
        [roiMenu addItem:[NSMenuItem separatorItem]];

        NSMenuItem *inspectorItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Annotation Inspector...", nil)
                                                                action:@selector(openAnnotationInspector:)
                                                         keyEquivalent:@"I"] autorelease];
        inspectorItem.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagShift;
        inspectorItem.target = mgr;
        [roiMenu addItem:inspectorItem];

        NSMenuItem *aiSegItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"AI & Threshold Segmentation...", nil)
                                                            action:@selector(openAISegmentation:)
                                                     keyEquivalent:@""] autorelease];
        aiSegItem.target = mgr;
        [roiMenu addItem:aiSegItem];

        // Curved Line Style submenu
        NSMenuItem *curveStyleRoot = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Curved Line Style", nil)
                                                                 action:nil
                                                          keyEquivalent:@""] autorelease];
        NSMenu *curveStyleMenu = [[[NSMenu alloc] initWithTitle:NSLocalizedString(@"Curved Line Style", nil)] autorelease];

        NSArray *colors = @[
            @[@"Cyan (#67e8f9)",    @"#67e8f9"],
            @[@"Lime (#a3ff65)",    @"#a3ff65"],
            @[@"Yellow (#fff12b)",  @"#fff12b"],
            @[@"Magenta (#f05cff)", @"#f05cff"],
            @[@"Rose (#fb7185)",    @"#fb7185"],
            @[@"White (#ffffff)",   @"#ffffff"],
        ];
        for (NSArray *pair in colors)
        {
            NSMenuItem *cItem = [[[NSMenuItem alloc] initWithTitle:pair[0]
                                                            action:@selector(selectCurvedLineColor:)
                                                     keyEquivalent:@""] autorelease];
            cItem.representedObject = pair[1];
            cItem.target = mgr;
            [curveStyleMenu addItem:cItem];
        }
        [curveStyleMenu addItem:[NSMenuItem separatorItem]];
        for (NSInteger w = 1; w <= 4; w++)
        {
            NSMenuItem *wItem = [[[NSMenuItem alloc] initWithTitle:[NSString stringWithFormat:@"Stroke Width: %ld px", (long)w]
                                                            action:@selector(selectCurvedLineWidth:)
                                                     keyEquivalent:@""] autorelease];
            wItem.tag = w;
            wItem.target = mgr;
            [curveStyleMenu addItem:wItem];
        }
        curveStyleRoot.submenu = curveStyleMenu;
        [roiMenu addItem:curveStyleRoot];
    }

    // 3. 2D Viewer menu additions: Viewer Inspector, Clinical/Research Mode & Hanging Protocols
    if (viewerMenu)
    {
        [viewerMenu addItem:[NSMenuItem separatorItem]];

        NSMenuItem *viewerInspectorItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"2D Viewer Inspector...", nil)
                                                                      action:@selector(toggleViewerInspector:)
                                                               keyEquivalent:@"i"] autorelease];
        viewerInspectorItem.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagOption;
        viewerInspectorItem.target = mgr;
        [viewerMenu addItem:viewerInspectorItem];

        NSMenuItem *modeRoot = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Viewer Mode", nil)
                                                           action:nil
                                                    keyEquivalent:@""] autorelease];
        NSMenu *modeMenu = [[[NSMenu alloc] initWithTitle:NSLocalizedString(@"Viewer Mode", nil)] autorelease];

        NSMenuItem *clinicalItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Clinical Mode (Essential Tools)", nil)
                                                               action:@selector(selectViewerMode:)
                                                        keyEquivalent:@""] autorelease];
        clinicalItem.tag = HorosViewerModeClinical;
        clinicalItem.target = mgr;
        [modeMenu addItem:clinicalItem];

        NSMenuItem *researchItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Research Mode (All Tools)", nil)
                                                               action:@selector(selectViewerMode:)
                                                        keyEquivalent:@""] autorelease];
        researchItem.tag = HorosViewerModeResearch;
        researchItem.target = mgr;
        [modeMenu addItem:researchItem];

        modeRoot.submenu = modeMenu;
        [viewerMenu addItem:modeRoot];

        NSMenuItem *hpAutoItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Auto-Apply Hanging Protocols", nil)
                                                             action:@selector(toggleHangingProtocols:)
                                                      keyEquivalent:@""] autorelease];
        hpAutoItem.target = mgr;
        [viewerMenu addItem:hpAutoItem];

        NSMenuItem *hpApplyItem = [[[NSMenuItem alloc] initWithTitle:NSLocalizedString(@"Apply Hanging Protocol Now", nil)
                                                              action:@selector(applyHangingProtocolNow:)
                                                       keyEquivalent:@""] autorelease];
        hpApplyItem.target = mgr;
        [viewerMenu addItem:hpApplyItem];
    }

    mgr.menusInstalled = YES;
}

#pragma mark - Actions

- (ViewerController *)frontmost2DViewer
{
    NSWindow *keyWin = [NSApp keyWindow];
    if ([[keyWin windowController] isKindOfClass:[ViewerController class]])
        return (ViewerController *)[keyWin windowController];
    return [[ViewerController getDisplayed2DViewers] firstObject];
}

- (void)viewWithoutImporting:(id)sender
{
    NSWindow *win = [[BrowserController currentBrowser] window];
    [HorosQuickOpenAndExport presentViewWithoutImportingPanelFromWindow:win];
}

- (void)exportPortableDICOMZip:(id)sender
{
    NSWindow *keyWin = [NSApp keyWindow];
    if ([[keyWin windowController] isKindOfClass:[ViewerController class]])
        [HorosQuickOpenAndExport exportPortableDICOMZipForViewer:(ViewerController *)[keyWin windowController]];
    else
        [HorosQuickOpenAndExport exportPortableDICOMZipForBrowser:[BrowserController currentBrowser]];
}

- (void)openDicomWebServer:(id)sender
{
    [[HorosDicomWebWindowController sharedController] showDicomWebBrowser:sender];
}

- (void)openAnnotationInspector:(id)sender
{
    [[HorosAnnotationInspectorController sharedInspector] showInspectorForViewer:[self frontmost2DViewer]];
}

- (void)openAISegmentation:(id)sender
{
    [[HorosAISegmentationController sharedController] showPanelForViewer:[self frontmost2DViewer]];
}

- (void)toggleViewerInspector:(id)sender
{
    [[HorosViewerInspectorController sharedInspector] toggleInspectorForViewer:[self frontmost2DViewer]];
}

- (void)selectCurvedLineColor:(NSMenuItem *)sender
{
    if ([sender.representedObject isKindOfClass:[NSString class]])
        [ROI setDefaultCurvedLineHexColor:(NSString *)sender.representedObject];
}

- (void)selectCurvedLineWidth:(NSMenuItem *)sender
{
    [ROI setDefaultCurvedLineThickness:(float)sender.tag];
}

- (void)selectViewerMode:(NSMenuItem *)sender
{
    [HorosViewerMode setCurrentMode:(HorosViewerModeType)sender.tag];
}

- (void)toggleHangingProtocols:(id)sender
{
    [HorosHangingProtocols setEnabled:![HorosHangingProtocols isEnabled]];
}

- (void)applyHangingProtocolNow:(id)sender
{
    ViewerController *v = [self frontmost2DViewer];
    if (v)
        [HorosHangingProtocols applyBestProtocolToViewer:v];
}

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem
{
    if (menuItem.action == @selector(selectViewerMode:))
    {
        menuItem.state = ([HorosViewerMode currentMode] == (HorosViewerModeType)menuItem.tag) ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (menuItem.action == @selector(toggleHangingProtocols:))
    {
        menuItem.state = [HorosHangingProtocols isEnabled] ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (menuItem.action == @selector(applyHangingProtocolNow:))
    {
        return ([self frontmost2DViewer] != nil);
    }
    if (menuItem.action == @selector(selectCurvedLineColor:))
    {
        NSString *cur = [[NSUserDefaults standardUserDefaults] stringForKey:@"HorosCurvedLineColorHex"] ?: @"#67e8f9";
        menuItem.state = [cur caseInsensitiveCompare:(NSString *)menuItem.representedObject] == NSOrderedSame ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    if (menuItem.action == @selector(selectCurvedLineWidth:))
    {
        NSInteger curW = (NSInteger)llroundf([ROI defaultCurvedLineThickness]);
        menuItem.state = (curW == menuItem.tag) ? NSControlStateValueOn : NSControlStateValueOff;
        return YES;
    }
    return YES;
}

@end
