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

#import "HorosViewerInspectorController.h"
#import "ViewerController.h"
#import "DCMView.h"
#import "DicomStudy.h"
#import "DicomSeries.h"
#import "Notifications.h"
#import "HorosAnnotationInspectorController.h"
#import "HorosAISegmentationController.h"
#import "HorosHangingProtocols.h"
#import "ROIManagerController.h"
#import "Horos-Swift.h"

@interface HorosViewerInspectorController ()
{
    ViewerController *_viewer;
    HorosViewerInspectorBridge *_bridge;
}
@end

@implementation HorosViewerInspectorController

static HorosViewerInspectorController *gSharedViewerInspector = nil;

+ (instancetype)sharedInspector
{
    if (!gSharedViewerInspector)
        gSharedViewerInspector = [[HorosViewerInspectorController alloc] init];
    return gSharedViewerInspector;
}

- (instancetype)init
{
    NSPanel *panel = [[[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 320, 620)
                                                 styleMask:(NSWindowStyleMaskTitled |
                                                            NSWindowStyleMaskClosable |
                                                            NSWindowStyleMaskResizable |
                                                            NSWindowStyleMaskUtilityWindow)
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    [panel setTitle:NSLocalizedString(@"2D Viewer Inspector", nil)];
    [panel setFloatingPanel:YES];
    [panel setBecomesKeyOnlyIfNeeded:YES];
    [panel setMinSize:NSMakeSize(300, 460)];
    [panel setFrameAutosaveName:@"HorosSwiftUIViewerInspector"];

    self = [super initWithWindow:panel];
    if (self)
    {
        _bridge = [[HorosViewerInspectorBridge alloc] init];

        __weak HorosViewerInspectorController *weakSelf = self;
        _bridge.onSetSlice = ^(NSInteger idx) {
            [weakSelf applySliceIndex:idx];
        };
        _bridge.onToggleCine = ^{
            [weakSelf toggleCine];
        };
        _bridge.onSetWLWW = ^(float wl, float ww) {
            [weakSelf applyWL:wl ww:ww];
        };
        _bridge.onSelectWLWWPreset = ^(NSString *name) {
            [weakSelf applyWLWWPreset:name];
        };
        _bridge.onSelectCLUT = ^(NSString *name) {
            [weakSelf applyCLUT:name];
        };
        _bridge.onSelectOpacity = ^(NSString *name) {
            [weakSelf applyOpacity:name];
        };
        _bridge.onSelectTool = ^(NSInteger tag) {
            [weakSelf selectToolTag:tag];
        };
        _bridge.onFlipHorizontal = ^{
            [weakSelf flipHorizontal];
        };
        _bridge.onFlipVertical = ^{
            [weakSelf flipVertical];
        };
        _bridge.onRotate90 = ^{
            [weakSelf rotate90];
        };
        _bridge.onResetSeries = ^{
            [weakSelf resetSeries];
        };
        _bridge.onOpenAnnotations = ^{
            [[HorosAnnotationInspectorController sharedInspector] showInspectorForViewer:[weakSelf resolveActiveViewer]];
        };
        _bridge.onOpenROIManager = ^{
            ViewerController *v = [weakSelf resolveActiveViewer];
            if (v) {
                ROIManagerController *mgr = [[ROIManagerController alloc] initWithViewer:v];
                [mgr showWindow:nil];
            }
        };
        _bridge.onOpenAISegmentation = ^{
            [[HorosAISegmentationController sharedController] showPanelForViewer:[weakSelf resolveActiveViewer]];
        };
        _bridge.onApplyHangingProtocol = ^{
            ViewerController *v = [weakSelf resolveActiveViewer];
            if (v) {
                [HorosHangingProtocols applyBestProtocolToViewer:v];
                [weakSelf syncFromViewer];
            }
        };

        NSView *hostedView = _bridge.view;
        hostedView.frame = panel.contentView.bounds;
        hostedView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [panel setContentView:hostedView];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(handleWindowKey:) name:NSWindowDidBecomeKeyNotification object:nil];
        [nc addObserver:self selector:@selector(handleViewerClosed:) name:OsirixCloseViewerNotification object:nil];
        [nc addObserver:self selector:@selector(scheduleSync:) name:OsirixDCMUpdateCurrentImageNotification object:nil];
        [nc addObserver:self selector:@selector(scheduleSync:) name:OsirixChangeWLWWNotification object:nil];
        [nc addObserver:self selector:@selector(scheduleSync:) name:OsirixUpdateWLWWMenuNotification object:nil];
        [nc addObserver:self selector:@selector(scheduleSync:) name:OsirixUpdateCLUTMenuNotification object:nil];
        [nc addObserver:self selector:@selector(scheduleSync:) name:OsirixUpdateOpacityMenuNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [_bridge release];
    [super dealloc];
}

- (nullable ViewerController *)resolveActiveViewer
{
    NSArray *viewers = [ViewerController getDisplayed2DViewers];
    if (_viewer && [viewers containsObject:_viewer])
        return _viewer;
    _viewer = [viewers firstObject];
    return _viewer;
}

- (void)showInspectorForViewer:(nullable ViewerController *)viewer
{
    if (viewer)
        _viewer = viewer;
    [self showWindow:nil];
    [[self window] makeKeyAndOrderFront:nil];
    [self syncFromViewer];
}

- (void)toggleInspectorForViewer:(nullable ViewerController *)viewer
{
    if ([[self window] isVisible]) {
        [[self window] orderOut:nil];
    } else {
        [self showInspectorForViewer:viewer];
    }
}

- (void)handleWindowKey:(NSNotification *)note
{
    NSWindow *w = [note object];
    if ([[w windowController] isKindOfClass:[ViewerController class]]) {
        _viewer = (ViewerController *)[w windowController];
        if ([[self window] isVisible])
            [self scheduleSync:nil];
    }
}

- (void)handleViewerClosed:(NSNotification *)note
{
    if ([note object] == _viewer)
        _viewer = nil;
    if ([[self window] isVisible])
        [self scheduleSync:nil];
}

- (void)scheduleSync:(NSNotification *)note
{
    if (![[self window] isVisible])
        return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(syncFromViewer) object:nil];
    [self performSelector:@selector(syncFromViewer) withObject:nil afterDelay:0.05];
}

- (void)syncFromViewer
{
    ViewerController *viewer = [self resolveActiveViewer];
    if (!viewer) {
        [_bridge setNoActiveViewer];
        return;
    }

    NSString *patientName = viewer.currentStudy.name ?: viewer.window.title ?: @"2D Viewer";
    NSString *seriesName = viewer.currentSeries.name ?: @"";
    NSString *modality = [viewer modality] ?: @"";
    NSInteger sliceCount = (NSInteger)[[viewer pixList] count];
    NSInteger sliceIndex = (NSInteger)[viewer imageIndex];

    NSDictionary *wlwwDict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"WLWW3"];
    NSMutableArray<NSString *> *wlwwKeys = [NSMutableArray arrayWithObject:NSLocalizedString(@"Default WL & WW", nil)];
    if (wlwwDict.count > 0) {
        NSArray<NSString *> *sorted = [[wlwwDict allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        [wlwwKeys addObjectsFromArray:sorted];
    }
    NSString *curWLWW = [viewer curWLWWMenu] ?: NSLocalizedString(@"Default WL & WW", nil);
    if (![wlwwKeys containsObject:curWLWW]) {
        [wlwwKeys insertObject:curWLWW atIndex:0];
    }

    NSDictionary *clutDict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"CLUT"];
    NSMutableArray<NSString *> *clutKeys = [NSMutableArray arrayWithObject:NSLocalizedString(@"No CLUT", nil)];
    if (clutDict.count > 0) {
        NSArray<NSString *> *sorted = [[clutDict allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        [clutKeys addObjectsFromArray:sorted];
    }
    NSString *curCLUT = [viewer curCLUTMenu] ?: NSLocalizedString(@"No CLUT", nil);
    if (![clutKeys containsObject:curCLUT]) {
        [clutKeys insertObject:curCLUT atIndex:0];
    }

    NSDictionary *opacityDict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"OPACITY"];
    NSMutableArray<NSString *> *opacityKeys = [NSMutableArray arrayWithObject:NSLocalizedString(@"Linear Table", nil)];
    if (opacityDict.count > 0) {
        NSArray<NSString *> *sorted = [[opacityDict allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        [opacityKeys addObjectsFromArray:sorted];
    }
    NSString *curOpacity = [viewer curOpacityMenu] ?: NSLocalizedString(@"Linear Table", nil);
    if (![opacityKeys containsObject:curOpacity]) {
        [opacityKeys insertObject:curOpacity atIndex:0];
    }

    NSInteger toolTag = (NSInteger)[[viewer imageView] currentTool];
    double zoomPct = MAX(1.0, (double)[viewer scaleValue] * 100.0);
    double rotDeg = (double)[viewer rotation];

    [_bridge updateWithPatientName:patientName
                        seriesName:seriesName
                          modality:modality
                        sliceIndex:sliceIndex
                        sliceCount:MAX(1, sliceCount)
                     isPlayingCine:[viewer isPlaying4D]
                                wl:[viewer curWL]
                                ww:[viewer curWW]
                        wlwwPreset:curWLWW
                       wlwwPresets:wlwwKeys
                              clut:curCLUT
                       clutPresets:clutKeys
                           opacity:curOpacity
                    opacityPresets:opacityKeys
                     activeToolTag:toolTag
                       zoomPercent:zoomPct
                   rotationDegrees:rotDeg];
}

#pragma mark - Actions

- (void)applySliceIndex:(NSInteger)idx
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v) return;
    NSInteger maxIdx = MAX(0, (NSInteger)[[v pixList] count] - 1);
    NSInteger clamped = MAX(0, MIN(idx, maxIdx));
    [v setImageIndex:(long)clamped];
}

- (void)toggleCine
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v) return;
    [v PlayStop:nil];
    [self scheduleSync:nil];
}

- (void)applyWL:(float)wl ww:(float)ww
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v) return;
    [v setWL:wl WW:MAX(1.0f, ww)];
}

- (void)applyWLWWPreset:(NSString *)name
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v || !name.length) return;
    NSDictionary *dict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"WLWW3"];
    NSArray *pair = [dict objectForKey:name];
    if ([pair isKindOfClass:[NSArray class]] && pair.count >= 2) {
        float wl = [pair[0] floatValue];
        float ww = [pair[1] floatValue];
        [v setWL:wl WW:ww];
        [v setCurWLWWMenu:name];
        [self scheduleSync:nil];
    } else if ([name isEqualToString:NSLocalizedString(@"Default WL & WW", nil)]) {
        [v setWL:0 WW:0];
        [v setCurWLWWMenu:name];
        [self scheduleSync:nil];
    }
}

- (void)applyCLUT:(NSString *)name
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v || !name.length) return;
    [v ApplyCLUTString:name];
    [self scheduleSync:nil];
}

- (void)applyOpacity:(NSString *)name
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v || !name.length) return;
    [v ApplyOpacityString:name];
    [self scheduleSync:nil];
}

- (void)selectToolTag:(NSInteger)tag
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v) return;
    [v setROIToolTag:(ToolMode)tag];
    [[v imageView] setCurrentTool:(ToolMode)tag];
}

- (void)flipHorizontal
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v) return;
    [[v imageView] flipHorizontal:nil];
    [self scheduleSync:nil];
}

- (void)flipVertical
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v) return;
    [[v imageView] flipVertical:nil];
    [self scheduleSync:nil];
}

- (void)rotate90
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v) return;
    float next = fmodf([v rotation] + 90.0f, 360.0f);
    [v setRotation:next];
    [self scheduleSync:nil];
}

- (void)resetSeries
{
    ViewerController *v = [self resolveActiveViewer];
    if (!v) return;
    [v revertSeries:nil];
    [self scheduleSync:nil];
}

@end
