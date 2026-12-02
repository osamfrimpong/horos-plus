//
//  HorosAnnotationInspectorController.m
//  Horos
//
//  Structured Annotation Inspector panel with live measurements, visibility toggle, delete, and JSON export.
//  Presented via native macOS SwiftUI (HorosAnnotationInspectorBridge).
//

#import "HorosAnnotationInspectorController.h"
#import "ViewerController.h"
#import "DCMView.h"
#import "ROI.h"
#import "MyPoint.h"
#import "DicomStudy.h"
#import "DicomSeries.h"
#import "Notifications.h"
#import "Horos-Swift.h"

@interface HorosAnnotationRow : NSObject
@property (nonatomic, retain) ROI *roi;
@property (nonatomic, assign) NSInteger sliceIndex;
@property (nonatomic, copy) NSString *typeLabel;
@property (nonatomic, copy) NSString *summary;
@end

@implementation HorosAnnotationRow
- (void)dealloc
{
    [_roi release];
    [_typeLabel release];
    [_summary release];
    [super dealloc];
}
@end

@interface HorosAnnotationInspectorController ()
{
    ViewerController *_viewer;
    NSMutableArray *_rows;
    HorosAnnotationInspectorBridge *_bridge;
}
@end

@implementation HorosAnnotationInspectorController

static HorosAnnotationInspectorController *gSharedInspector = nil;

+ (HorosAnnotationInspectorController *)sharedInspector
{
    if (!gSharedInspector)
        gSharedInspector = [[HorosAnnotationInspectorController alloc] init];
    return gSharedInspector;
}

+ (NSString *)labelForROIType:(ToolMode)type
{
    switch (type)
    {
        case tMesure:        return @"Length";
        case tROI:           return @"Rectangle";
        case tOval:          return @"Oval";
        case tOPolygon:      return @"Open Polygon";
        case tCPolygon:      return @"Closed Polygon";
        case tAngle:         return @"Angle";
        case tText:          return @"Text";
        case tArrow:         return @"Arrow";
        case tPencil:        return @"Pencil";
        case t2DPoint:       return @"2D Point";
        case tPlain:         return @"Brush";
        case tAxis:          return @"Bone Axis";
        case tDynAngle:      return @"Dynamic Angle";
        case tTAGT:          return @"Perpendicular";
        case tCTR:           return @"Cardiothoracic Ratio";
        case tBidirectional: return @"Bidirectional / RECIST";
        case tCobbAngle:     return @"Cobb Angle";
        case tCurvedLine:    return @"Curved Line";
        default:             return @"Annotation";
    }
}

- (id)init
{
    NSPanel *panel = [[[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 420, 500)
                                                 styleMask:(NSWindowStyleMaskTitled |
                                                            NSWindowStyleMaskClosable |
                                                            NSWindowStyleMaskResizable |
                                                            NSWindowStyleMaskUtilityWindow)
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    [panel setTitle:NSLocalizedString(@"Annotations", nil)];
    [panel setFloatingPanel:YES];
    [panel setBecomesKeyOnlyIfNeeded:YES];
    [panel setMinSize:NSMakeSize(340, 320)];
    [panel setFrameAutosaveName:@"HorosAnnotationInspectorPanel"];

    self = [super initWithWindow:panel];
    if (self)
    {
        _rows = [[NSMutableArray alloc] init];
        _bridge = [[HorosAnnotationInspectorBridge alloc] init];

        __weak HorosAnnotationInspectorController *weakSelf = self;
        _bridge.onSelectRow = ^(NSInteger rowIndex) {
            [weakSelf selectRowAtIndex:rowIndex];
        };
        _bridge.onToggleVisibility = ^(NSInteger rowIndex) {
            [weakSelf toggleVisibilityAtIndex:rowIndex];
        };
        _bridge.onDeleteRow = ^(NSInteger rowIndex) {
            [weakSelf deleteAnnotationAtIndex:rowIndex];
        };
        _bridge.onExportJSON = ^{
            [weakSelf exportAnnotationsJSON:nil];
        };

        NSView *hostedView = _bridge.view;
        hostedView.frame = panel.contentView.bounds;
        hostedView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [panel setContentView:hostedView];

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self selector:@selector(handleROINotification:) name:OsirixAddROINotification object:nil];
        [nc addObserver:self selector:@selector(handleROINotification:) name:OsirixRemoveROINotification object:nil];
        [nc addObserver:self selector:@selector(handleROINotification:) name:OsirixROIChangeNotification object:nil];
        [nc addObserver:self selector:@selector(handleROINotification:) name:OsirixROISelectedNotification object:nil];
        [nc addObserver:self selector:@selector(handleROINotification:) name:OsirixROIRemovedFromArrayNotification object:nil];
        [nc addObserver:self selector:@selector(handleViewerClosed:) name:OsirixCloseViewerNotification object:nil];
        [nc addObserver:self selector:@selector(handleWindowKey:) name:NSWindowDidBecomeKeyNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _bridge.onSelectRow = nil;
    _bridge.onToggleVisibility = nil;
    _bridge.onDeleteRow = nil;
    _bridge.onExportJSON = nil;
    [_bridge release];
    [_rows release];
    [super dealloc];
}

- (ViewerController *)resolveActiveViewer
{
    NSArray *viewers = [ViewerController getDisplayed2DViewers];
    if (_viewer && [viewers containsObject:_viewer])
        return _viewer;
    _viewer = [viewers firstObject];
    return _viewer;
}

- (void)showInspectorForViewer:(ViewerController *)viewer
{
    if (viewer)
        _viewer = viewer;
    [self showWindow:nil];
    [[self window] makeKeyAndOrderFront:nil];
    [self reloadAnnotations];
}

- (void)handleWindowKey:(NSNotification *)note
{
    NSWindow *w = [note object];
    if ([[w windowController] isKindOfClass:[ViewerController class]])
    {
        _viewer = (ViewerController *)[w windowController];
        if ([[self window] isVisible])
            [self reloadAnnotations];
    }
}

- (void)handleViewerClosed:(NSNotification *)note
{
    if ([note object] == _viewer)
        _viewer = nil;
    if ([[self window] isVisible])
        [self reloadAnnotations];
}

- (void)handleROINotification:(NSNotification *)note
{
    if (![[self window] isVisible])
        return;
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reloadAnnotations) object:nil];
    [self performSelector:@selector(reloadAnnotations) withObject:nil afterDelay:0.05];
}

- (void)reloadAnnotations
{
    [_rows removeAllObjects];
    ViewerController *viewer = [self resolveActiveViewer];

    if (!viewer)
    {
        [_bridge updateWithStudyTitle:NSLocalizedString(@"No active 2D viewer", nil)
                      hasActiveViewer:NO
                                items:@[]];
        return;
    }

    NSString *studyTitle = viewer.currentStudy.name ?: viewer.window.title ?: @"2D Viewer";
    NSMutableArray<HorosAnnotationItemDTO *> *dtos = [NSMutableArray array];

    NSMutableArray *seriesRoiList = [viewer roiList];
    for (NSInteger slice = 0; slice < (NSInteger)[seriesRoiList count]; slice++)
    {
        NSArray *sliceROIs = [seriesRoiList objectAtIndex:slice];
        for (ROI *roi in sliceROIs)
        {
            HorosAnnotationRow *row = [[[HorosAnnotationRow alloc] init] autorelease];
            row.roi = roi;
            row.sliceIndex = slice;
            row.typeLabel = [HorosAnnotationInspectorController labelForROIType:roi.type];
            row.summary = [roi summaryMeasurementString] ?: @"";
            NSInteger idx = (NSInteger)_rows.count;
            [_rows addObject:row];

            HorosAnnotationItemDTO *dto = [[[HorosAnnotationItemDTO alloc] initWithRowIndex:idx
                                                                                sliceNumber:(slice + 1)
                                                                                       name:(roi.name ?: @"")
                                                                                  typeLabel:(row.typeLabel ?: @"Annotation")
                                                                                measurement:(row.summary ?: @"")
                                                                                   isHidden:roi.hidden] autorelease];
            [dtos addObject:dto];
        }
    }

    [_bridge updateWithStudyTitle:studyTitle hasActiveViewer:YES items:dtos];
}

- (void)selectRowAtIndex:(NSInteger)rowIndex
{
    if (rowIndex < 0 || rowIndex >= (NSInteger)_rows.count || !_viewer)
        return;

    HorosAnnotationRow *row = [_rows objectAtIndex:rowIndex];
    [_viewer setImageIndex:row.sliceIndex];
    for (ROI *r in [[_viewer imageView] curRoiList])
        [r setROIMode:(r == row.roi) ? ROI_selected : ROI_sleep];
    [[_viewer imageView] setNeedsDisplay:YES];
}

- (void)toggleVisibilityAtIndex:(NSInteger)rowIndex
{
    if (rowIndex < 0 || rowIndex >= (NSInteger)_rows.count)
        return;
    HorosAnnotationRow *row = [_rows objectAtIndex:rowIndex];
    row.roi.hidden = !row.roi.hidden;
    [[_viewer imageView] setNeedsDisplay:YES];
    [self reloadAnnotations];
}

- (void)deleteAnnotationAtIndex:(NSInteger)rowIndex
{
    if (rowIndex < 0 || rowIndex >= (NSInteger)_rows.count || !_viewer)
        return;
    HorosAnnotationRow *row = [_rows objectAtIndex:rowIndex];
    [_viewer addToUndoQueue:@"roi"];
    NSMutableArray *sliceROIs = [[_viewer roiList] objectAtIndex:row.sliceIndex];
    [[NSNotificationCenter defaultCenter] postNotificationName:OsirixRemoveROINotification object:row.roi userInfo:nil];
    [sliceROIs removeObject:row.roi];
    [[NSNotificationCenter defaultCenter] postNotificationName:OsirixROIRemovedFromArrayNotification object:nil userInfo:nil];
    [[_viewer imageView] setNeedsDisplay:YES];
    [self reloadAnnotations];
}

- (IBAction)exportAnnotationsJSON:(id)sender
{
    if (!_rows.count || !_viewer)
        return;

    NSSavePanel *save = [NSSavePanel savePanel];
    [save setTitle:NSLocalizedString(@"Export Annotations JSON", nil)];
    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    [df setDateFormat:@"yyyy-MM-dd"];
    [save setNameFieldStringValue:[NSString stringWithFormat:@"horos-annotations-%@.json", [df stringFromDate:[NSDate date]]]];
    [save setAllowedFileTypes:@[@"json"]];

    [save beginSheetModalForWindow:[self window] completionHandler:^(NSInteger result) {
        if (result != NSModalResponseOK || !save.URL)
            return;

        NSMutableArray *jsonAnnotations = [NSMutableArray arrayWithCapacity:_rows.count];
        for (HorosAnnotationRow *row in _rows)
        {
            ROI *roi = row.roi;
            NSMutableArray *pts = [NSMutableArray array];
            for (MyPoint *mp in roi.points)
                [pts addObject:@[@(mp.x), @(mp.y)]];

            NSDictionary *stats = [roi dataString] ?: @{};
            [jsonAnnotations addObject:@{
                @"sliceIndex": @(row.sliceIndex),
                @"type": row.typeLabel ?: @"Annotation",
                @"toolMode": @(roi.type),
                @"name": roi.name ?: @"",
                @"comments": roi.comments ?: @"",
                @"hidden": @(roi.hidden),
                @"summary": row.summary ?: @"",
                @"points": pts,
                @"metrics": stats,
            }];
        }

        NSISO8601DateFormatter *iso = [[[NSISO8601DateFormatter alloc] init] autorelease];
        NSDictionary *payload = @{
            @"format": @"horos.annotations.v1",
            @"exportedAt": [iso stringFromDate:[NSDate date]] ?: @"",
            @"patientName": _viewer.currentStudy.name ?: @"",
            @"patientID": _viewer.currentStudy.patientID ?: @"",
            @"studyInstanceUID": _viewer.currentStudy.studyInstanceUID ?: @"",
            @"seriesInstanceUID": _viewer.currentSeries.seriesDICOMUID ?: @"",
            @"annotations": jsonAnnotations,
        };

        NSError *err = nil;
        NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:NSJSONWritingPrettyPrinted error:&err];
        if (data)
            [data writeToURL:save.URL atomically:YES];
    }];
}

#pragma mark - Legacy NSTableViewDataSource / Delegate Compatibility

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return (NSInteger)_rows.count;
}

@end
