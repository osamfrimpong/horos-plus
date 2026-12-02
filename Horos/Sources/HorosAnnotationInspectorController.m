//
//  HorosAnnotationInspectorController.m
//  Horos
//
//  Structured Annotation Inspector panel with live measurements, visibility toggle, delete, and JSON export.
//

#import "HorosAnnotationInspectorController.h"
#import "ViewerController.h"
#import "DCMView.h"
#import "ROI.h"
#import "MyPoint.h"
#import "DicomStudy.h"
#import "DicomSeries.h"
#import "Notifications.h"
#import "HorosUITheme.h"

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
    NSTableView *_tableView;
    NSTextField *_headerLabel;
    NSTextField *_countLabel;
    NSButton *_visibilityButton;
    NSButton *_deleteButton;
    NSButton *_exportButton;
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
    NSPanel *panel = [[[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 380, 480)
                                                 styleMask:(NSWindowStyleMaskTitled |
                                                            NSWindowStyleMaskClosable |
                                                            NSWindowStyleMaskResizable |
                                                            NSWindowStyleMaskUtilityWindow)
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    [panel setTitle:NSLocalizedString(@"Annotations", nil)];
    [panel setFloatingPanel:YES];
    [panel setBecomesKeyOnlyIfNeeded:YES];
    [panel setMinSize:NSMakeSize(320, 300)];
    [panel setFrameAutosaveName:@"HorosAnnotationInspectorPanel"];

    self = [super initWithWindow:panel];
    if (self)
    {
        _rows = [[NSMutableArray alloc] init];
        [self buildUI];
        [HorosUITheme applyToWindow:panel];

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
    [_rows release];
    [super dealloc];
}

- (void)buildUI
{
    NSView *root = [[self window] contentView];
    NSRect bounds = [root bounds];

    _headerLabel = [[[NSTextField alloc] initWithFrame:NSMakeRect(12, NSHeight(bounds) - 30, NSWidth(bounds) - 104, 18)] autorelease];
    [_headerLabel setEditable:NO];
    [_headerLabel setSelectable:NO];
    [_headerLabel setBezeled:NO];
    [_headerLabel setDrawsBackground:NO];
    [_headerLabel setFont:[NSFont boldSystemFontOfSize:12]];
    [_headerLabel setStringValue:NSLocalizedString(@"No active 2D viewer", nil)];
    [_headerLabel setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [root addSubview:_headerLabel];

    _countLabel = [[[NSTextField alloc] initWithFrame:NSMakeRect(NSWidth(bounds) - 90, NSHeight(bounds) - 30, 78, 18)] autorelease];
    [_countLabel setEditable:NO];
    [_countLabel setSelectable:NO];
    [_countLabel setBezeled:NO];
    [_countLabel setDrawsBackground:NO];
    [_countLabel setAlignment:NSTextAlignmentRight];
    [_countLabel setFont:[NSFont systemFontOfSize:11]];
    [_countLabel setTextColor:[NSColor secondaryLabelColor]];
    [_countLabel setStringValue:@"0 items"];
    [_countLabel setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    [root addSubview:_countLabel];

    NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 44, NSWidth(bounds), NSHeight(bounds) - 82)] autorelease];
    [scroll setHasVerticalScroller:YES];
    [scroll setAutohidesScrollers:YES];
    [scroll setBorderType:NSNoBorder];
    [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];

    _tableView = [[[NSTableView alloc] initWithFrame:scroll.bounds] autorelease];
    [_tableView setUsesAlternatingRowBackgroundColors:YES];
    [_tableView setRowHeight:22.0];
    [_tableView setDataSource:self];
    [_tableView setDelegate:self];

    NSTableColumn *colSlice = [[[NSTableColumn alloc] initWithIdentifier:@"slice"] autorelease];
    [colSlice setTitle:@"#"];
    [colSlice setWidth:36];
    [colSlice setMinWidth:28];
    [_tableView addTableColumn:colSlice];

    NSTableColumn *colName = [[[NSTableColumn alloc] initWithIdentifier:@"name"] autorelease];
    [colName setTitle:NSLocalizedString(@"Annotation", nil)];
    [colName setWidth:140];
    [colName setMinWidth:90];
    [_tableView addTableColumn:colName];

    NSTableColumn *colValue = [[[NSTableColumn alloc] initWithIdentifier:@"value"] autorelease];
    [colValue setTitle:NSLocalizedString(@"Measurement", nil)];
    [colValue setWidth:185];
    [colValue setMinWidth:100];
    [_tableView addTableColumn:colValue];

    [scroll setDocumentView:_tableView];
    [root addSubview:scroll];

    _visibilityButton = [[[NSButton alloc] initWithFrame:NSMakeRect(10, 9, 86, 26)] autorelease];
    [_visibilityButton setBezelStyle:NSBezelStyleRounded];
    [_visibilityButton setTitle:NSLocalizedString(@"Hide", nil)];
    [_visibilityButton setTarget:self];
    [_visibilityButton setAction:@selector(toggleSelectedVisibility:)];
    [_visibilityButton setAutoresizingMask:NSViewMaxXMargin | NSViewMaxYMargin];
    [root addSubview:_visibilityButton];

    _deleteButton = [[[NSButton alloc] initWithFrame:NSMakeRect(102, 9, 76, 26)] autorelease];
    [_deleteButton setBezelStyle:NSBezelStyleRounded];
    [_deleteButton setTitle:NSLocalizedString(@"Delete", nil)];
    [_deleteButton setTarget:self];
    [_deleteButton setAction:@selector(deleteSelectedAnnotation:)];
    [_deleteButton setAutoresizingMask:NSViewMaxXMargin | NSViewMaxYMargin];
    [root addSubview:_deleteButton];

    _exportButton = [[[NSButton alloc] initWithFrame:NSMakeRect(NSWidth(bounds) - 134, 9, 124, 26)] autorelease];
    [_exportButton setBezelStyle:NSBezelStyleRounded];
    [_exportButton setTitle:NSLocalizedString(@"Export JSON...", nil)];
    [_exportButton setTarget:self];
    [_exportButton setAction:@selector(exportAnnotationsJSON:)];
    [_exportButton setAutoresizingMask:NSViewMinXMargin | NSViewMaxYMargin];
    [root addSubview:_exportButton];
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
        [_headerLabel setStringValue:NSLocalizedString(@"No active 2D viewer", nil)];
        [_countLabel setStringValue:@"0 items"];
        [_tableView reloadData];
        [self updateButtons];
        return;
    }

    NSString *studyTitle = viewer.currentStudy.name ?: viewer.window.title ?: @"2D Viewer";
    [_headerLabel setStringValue:studyTitle];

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
            [_rows addObject:row];
        }
    }

    [_countLabel setStringValue:[NSString stringWithFormat:@"%lu %@", (unsigned long)_rows.count, _rows.count == 1 ? @"item" : @"items"]];
    [_tableView reloadData];
    [self updateButtons];
}

- (void)updateButtons
{
    NSInteger sel = [_tableView selectedRow];
    BOOL hasSel = (sel >= 0 && sel < (NSInteger)_rows.count);
    [_visibilityButton setEnabled:hasSel];
    [_deleteButton setEnabled:hasSel];
    [_exportButton setEnabled:(_rows.count > 0)];

    if (hasSel)
    {
        HorosAnnotationRow *row = [_rows objectAtIndex:sel];
        [_visibilityButton setTitle:row.roi.hidden ? NSLocalizedString(@"Show", nil) : NSLocalizedString(@"Hide", nil)];
    }
    else
    {
        [_visibilityButton setTitle:NSLocalizedString(@"Hide", nil)];
    }
}

- (IBAction)toggleSelectedVisibility:(id)sender
{
    NSInteger sel = [_tableView selectedRow];
    if (sel < 0 || sel >= (NSInteger)_rows.count)
        return;
    HorosAnnotationRow *row = [_rows objectAtIndex:sel];
    row.roi.hidden = !row.roi.hidden;
    [[_viewer imageView] setNeedsDisplay:YES];
    [_tableView reloadData];
    [self updateButtons];
}

- (IBAction)deleteSelectedAnnotation:(id)sender
{
    NSInteger sel = [_tableView selectedRow];
    if (sel < 0 || sel >= (NSInteger)_rows.count || !_viewer)
        return;
    HorosAnnotationRow *row = [_rows objectAtIndex:sel];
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

#pragma mark - NSTableViewDataSource / Delegate

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return (NSInteger)_rows.count;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)rowIndex
{
    if (rowIndex < 0 || rowIndex >= (NSInteger)_rows.count)
        return @"";
    HorosAnnotationRow *row = [_rows objectAtIndex:rowIndex];
    NSString *ident = [tableColumn identifier];
    if ([ident isEqualToString:@"slice"])
        return [NSString stringWithFormat:@"%ld", (long)(row.sliceIndex + 1)];
    if ([ident isEqualToString:@"name"])
    {
        NSString *prefix = row.roi.hidden ? @"[Hidden] " : @"";
        NSString *roiName = row.roi.name.length ? row.roi.name : row.typeLabel;
        return [NSString stringWithFormat:@"%@%@", prefix, roiName];
    }
    return row.summary.length ? row.summary : row.typeLabel;
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
    [self updateButtons];
    NSInteger sel = [_tableView selectedRow];
    if (sel < 0 || sel >= (NSInteger)_rows.count || !_viewer)
        return;

    HorosAnnotationRow *row = [_rows objectAtIndex:sel];
    [_viewer setImageIndex:row.sliceIndex];
    for (ROI *r in [[_viewer imageView] curRoiList])
        [r setROIMode:(r == row.roi) ? ROI_selected : ROI_sleep];
    [[_viewer imageView] setNeedsDisplay:YES];
}

@end
