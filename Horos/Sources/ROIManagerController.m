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

#import "ROIManagerController.h"
#import "Notifications.h"
#import "Horos-Swift.h"

@interface ROIManagerController ()
{
    HorosROIManagerBridge *_swiftBridge;
}
@end

@implementation ROIManagerController

- (id) initWithViewer:(ViewerController*) v
{
    viewer = nil;

    self = [super initWithWindowNibName:@"ROIManager"];
    if (!self)
        return nil;

    NSWindow *win = [self window];
    [win setFrameAutosaveName:@"ROIManagerWindow"];
    [win setTitle:NSLocalizedString(@"ROI Manager", nil)];
    [win setMinSize:NSMakeSize(380, 280)];

    _swiftBridge = [[HorosROIManagerBridge alloc] init];
    __weak ROIManagerController *weakSelf = self;
    _swiftBridge.onRenameRow = ^(NSInteger rowIndex, NSString *newName) {
        [weakSelf renameROIAtRow:rowIndex toName:newName];
    };
    _swiftBridge.onDeleteRows = ^(NSArray<NSNumber *> *indices) {
        [weakSelf deleteROIsAtRows:indices];
    };

    NSView *hostedView = _swiftBridge.view;
    hostedView.frame = win.contentView.bounds;
    hostedView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [win setContentView:hostedView];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver: self
           selector: @selector(CloseViewerNotification:)
               name: OsirixCloseViewerNotification
             object: nil];
    [nc addObserver: self
           selector: @selector(roiListModification:)
               name: OsirixROIChangeNotification
             object: nil];
    [nc addObserver: self
           selector: @selector(fireUpdate:)
               name: OsirixRemoveROINotification
             object: nil];
    [nc addObserver: self
           selector: @selector(roiListModification:)
               name: OsirixDCMUpdateCurrentImageNotification
             object: nil];
    [nc addObserver: self
           selector: @selector(roiListModification:)
               name: OsirixROISelectedNotification
             object: nil];

    viewer = v;
    if ([[viewer pixList] count] > 0) {
        DCMPix *curPix = [[viewer pixList] objectAtIndex:0];
        pixelSpacingZ = [curPix sliceInterval];
    }

    [self syncSwiftUI];
    [self fireUpdate: nil];

    return self;
}

- (void)syncSwiftUI
{
    if (!viewer) {
        [_swiftBridge updateWithSliceTitle:NSLocalizedString(@"No Active Viewer", nil) rows:@[]];
        return;
    }

    NSInteger curIdx = [[viewer imageView] curImage];
    NSArray *roiLists = [viewer roiList];
    if (curIdx < 0 || curIdx >= (NSInteger)roiLists.count) {
        [_swiftBridge updateWithSliceTitle:NSLocalizedString(@"Current Slice ROIs", nil) rows:@[]];
        return;
    }

    NSArray *curRoiList = [roiLists objectAtIndex:curIdx];
    NSString *sliceTitle = [NSString stringWithFormat:NSLocalizedString(@"Slice %ld of %lu", nil),
                            (long)(curIdx + 1), (unsigned long)roiLists.count];

    NSMutableArray<HorosROIManagerRowDTO *> *dtos = [NSMutableArray arrayWithCapacity:curRoiList.count];
    for (NSUInteger i = 0; i < curRoiList.count; i++) {
        ROI *roi = [curRoiList objectAtIndex:i];
        float area = [roi roiArea];
        NSString *areaText = (isfinite(area) && area > 0.0f) ? [NSString stringWithFormat:@"%.2f", area] : @"—";

        NSString *volumeText = NSLocalizedString(@"n/a", @"Abreviation for not available");
#ifndef OSIRIX_LIGHT
        float volume = [viewer computeVolume:roi points:nil error:nil];
        if (volume) {
            if (volume < 10.0f)
                volumeText = [NSString stringWithFormat:@"%2.5f", volume];
            else
                volumeText = [NSString stringWithFormat:@"%2.2f", volume];
        }
#endif

        HorosROIManagerRowDTO *dto = [[[HorosROIManagerRowDTO alloc] initWithRowIndex:(NSInteger)i
                                                                         displayIndex:(NSInteger)(i + 1)
                                                                                 name:(roi.name ?: @"")
                                                                             areaText:areaText
                                                                           volumeText:volumeText] autorelease];
        [dtos addObject:dto];
    }

    [_swiftBridge updateWithSliceTitle:sliceTitle rows:dtos];
}

- (void)renameROIAtRow:(NSInteger)rowIndex toName:(NSString *)newName
{
    if (!viewer || !newName.length) return;
    NSMutableArray *curRoiList = [[viewer roiList] objectAtIndex:[[viewer imageView] curImage]];
    if (rowIndex < 0 || rowIndex >= (NSInteger)curRoiList.count) return;
    ROI *editedROI = [curRoiList objectAtIndex:rowIndex];
    [viewer renameSeriesROIwithName:[editedROI name] newName:newName];
    [self syncSwiftUI];
}

- (void)deleteROIsAtRows:(NSArray<NSNumber *> *)indices
{
    if (!viewer || !indices.count) return;
    NSMutableArray *curRoiList = [[viewer roiList] objectAtIndex:[[viewer imageView] curImage]];
    NSMutableArray<NSString *> *namesToDelete = [NSMutableArray array];
    for (NSNumber *n in indices) {
        NSInteger idx = [n integerValue];
        if (idx >= 0 && idx < (NSInteger)curRoiList.count) {
            NSString *name = [[curRoiList objectAtIndex:idx] name];
            if (name.length && ![namesToDelete containsObject:name]) {
                [namesToDelete addObject:name];
            }
        }
    }
    for (NSString *name in namesToDelete) {
        [viewer deleteSeriesROIwithName:name];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:OsirixUpdateViewNotification object:nil userInfo:nil];
    [self syncSwiftUI];
}

- (void)tableView:(NSTableView *)aTableView
   setObjectValue:(id)anObject
   forTableColumn:(NSTableColumn *)aTableColumn
              row:(NSInteger)rowIndex
{
    if ([anObject isKindOfClass:[NSString class]]) {
        [self renameROIAtRow:rowIndex toName:(NSString *)anObject];
    }
}

- (void) keyDown:(NSEvent *)event
{
    if( [[event characters] length] == 0) return;

    unichar c = [[event characters] characterAtIndex:0];

    if( c == NSDeleteFunctionKey || c == NSDeleteCharacter || c == NSBackspaceCharacter || c == NSDeleteCharFunctionKey)
    {
        [self deleteROI: self];
    }
}

- (IBAction)deleteROI:(id)sender
{
    NSArray<NSNumber *> *selected = _swiftBridge.selectedRowIndices;
    if (selected.count > 0) {
        [self deleteROIsAtRows:selected];
    }
}

- (void) roiListModification: (NSNotification*) note
{
    [self syncSwiftUI];
}

- (void) fireUpdate: (NSNotification*) note
{
    [NSTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(roiListModification:) userInfo:nil repeats:NO];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)aTableView
{
    if (!viewer) return 0;
    NSMutableArray *curRoiList = [[viewer roiList] objectAtIndex:[[viewer imageView] curImage]];
    return [curRoiList count];
}

- (id)tableView:(NSTableView *)aTableView
    objectValueForTableColumn:(NSTableColumn *)aTableColumn
            row:(NSInteger)row
{
    if (viewer == nil) return nil;
    NSMutableArray *curRoiList = [[viewer roiList] objectAtIndex:[[viewer imageView] curImage]];
    if ([curRoiList count] <= (NSUInteger)row) return nil;
    if ([[aTableColumn identifier] isEqualToString:@"Index"]) return [NSString stringWithFormat:@"%d", (int)row + 1];
    if ([[aTableColumn identifier] isEqualToString:@"Name"]) return [[curRoiList objectAtIndex:row] name];
    if ([[aTableColumn identifier] isEqualToString:@"area"]) return [NSNumber numberWithFloat:[[curRoiList objectAtIndex:row] roiArea]];
    return nil;
}

-(void) CloseViewerNotification:(NSNotification*) note
{
    if( [note object] == viewer)
    {
        viewer = nil;
        NSLog( @"ROIManager CloseViewerNotification");
        [[self window] close];
    }
}

- (void)windowWillClose:(NSNotification *)notification
{
    [[self window] setAcceptsMouseMovedEvents: NO];
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    NSLog( @"ROIManager windowWillClose");
    [self autorelease];
}

- (void) dealloc
{
    NSLog( @"ROIManager dealloc");
    _swiftBridge.onRenameRow = nil;
    _swiftBridge.onDeleteRows = nil;
    [_swiftBridge release];
    [tableView setDataSource: nil];
    viewer = nil;
    [[NSNotificationCenter defaultCenter] removeObserver: self];
    [super dealloc];
}
@end
