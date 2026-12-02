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

#import "LogWindowController.h"
#import "BrowserController.h"
#import "DicomDatabase.h"
#import "NSUserDefaults+OsiriX.h"
#import "Horos-Swift.h"

static char kHorosLogArrayObservingContext;

@interface LogWindowController ()
{
    HorosLogWindowBridge *_swiftBridge;
    BOOL _observingControllers;
}
@end

@implementation LogWindowController

- (NSArray<HorosLogEntryDTO *> *)dtosFromArrayController:(NSArrayController *)controller prefix:(NSString *)prefix
{
    NSArray *objects = [controller arrangedObjects];
    if (![objects isKindOfClass:[NSArray class]] || objects.count == 0) {
        return @[];
    }

    NSDateFormatter *df = [NSUserDefaults dateTimeFormatter];
    NSMutableArray<HorosLogEntryDTO *> *result = [NSMutableArray arrayWithCapacity:objects.count];

    for (NSUInteger i = 0; i < objects.count; i++) {
        NSManagedObject *o = [objects objectAtIndex:i];
        NSDate *start = [o valueForKey:@"startTime"];
        NSDate *end = [o valueForKey:@"endTime"];
        NSString *startStr = [start isKindOfClass:[NSDate class]] ? ([df stringFromDate:start] ?: @"") : @"";
        NSString *endStr = [end isKindOfClass:[NSDate class]] ? ([df stringFromDate:end] ?: @"") : @"";
        NSString *patient = [[o valueForKey:@"patientName"] description] ?: @"";
        NSString *study = [[o valueForKey:@"studyName"] description] ?: @"";
        NSString *origin = [[o valueForKey:@"originName"] description] ?: @"";
        NSString *dest = [[o valueForKey:@"destinationName"] description] ?: @"";
        NSNumber *numImages = [o valueForKey:@"numberImages"];
        NSNumber *numSent = [o valueForKey:@"numberSent"];
        NSNumber *numError = [o valueForKey:@"numberError"];
        NSString *msg = [[o valueForKey:@"message"] description] ?: @"";

        NSString *imgSummary = @"";
        if (numSent && numImages) {
            imgSummary = [NSString stringWithFormat:@"%ld / %ld", (long)numSent.integerValue, (long)numImages.integerValue];
        } else if (numImages) {
            imgSummary = [NSString stringWithFormat:@"%ld", (long)numImages.integerValue];
        }

        BOOL hasErr = (numError != nil && numError.integerValue > 0) ||
                      ([msg rangeOfString:@"error" options:NSCaseInsensitiveSearch].location != NSNotFound) ||
                      ([msg rangeOfString:@"fail" options:NSCaseInsensitiveSearch].location != NSNotFound);

        NSString *uid = [NSString stringWithFormat:@"%@-%lu-%@", prefix, (unsigned long)i, o.objectID.URIRepresentation.absoluteString ?: @""];
        HorosLogEntryDTO *dto = [[[HorosLogEntryDTO alloc] initWithEntryID:uid
                                                             startTimeText:startStr
                                                               endTimeText:endStr
                                                               patientName:patient
                                                                 studyName:study
                                                                originName:origin
                                                           destinationName:dest
                                                              imageSummary:imgSummary
                                                                   message:(msg.length ? msg : @"OK")
                                                                  hasError:hasErr] autorelease];
        [result addObject:dto];
    }

    return result;
}

- (void)syncSwiftUILogs
{
    if (!_swiftBridge) return;
    BOOL active = [[BrowserController currentBrowser] isNetworkLogsActive];
    [_swiftBridge updateWithReceive:[self dtosFromArrayController:receive prefix:@"rx"]
                               send:[self dtosFromArrayController:send prefix:@"tx"]
                               move:[self dtosFromArrayController:move prefix:@"mv"]
                                web:[self dtosFromArrayController:web prefix:@"wb"]
                  networkLogsActive:active];
}

- (void)scheduleSyncLogs
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(syncSwiftUILogs) object:nil];
    [self performSelector:@selector(syncSwiftUILogs) withObject:nil afterDelay:0.08];
}

- (void)exportForTag:(NSInteger)tag
{
    NSArray *a = nil;
    NSString *filename = nil;

    switch (tag)
    {
        case 1: a = [receive arrangedObjects]; filename = @"ReceiveLog.csv"; break;
        case 2: a = [send arrangedObjects]; filename = @"SendLog.csv"; break;
        case 3: a = [move arrangedObjects]; filename = @"MoveLog.csv"; break;
        case 4: a = [web arrangedObjects]; filename = @"WebLog.csv"; break;
        default: return;
    }

    NSMutableString *csv = [NSMutableString string];
    NSArray *logEntries = [[[[BrowserController.currentBrowser.database.managedObjectModel entitiesByName] objectForKey:@"LogEntry"] attributesByName] allKeys];
    if (!logEntries.count) return;

    NSMutableString *line = [NSMutableString string];
    for (NSString *name in logEntries)
    {
        [line appendString: name];
        [line appendString: @","];
    }
    [line deleteCharactersInRange: NSMakeRange([line length] - 1, 1)];
    [csv appendString: line];
    [csv appendString: @"\n"];

    for (NSManagedObject *o in a)
    {
        line = [NSMutableString string];
        for (NSString *name in logEntries)
        {
            if ([o valueForKey: name])
            {
                if ([[o valueForKey: name] isKindOfClass: [NSDate class]])
                    [line appendString:[[[NSUserDefaults dateTimeFormatter] stringFromDate:[o valueForKey:name]] stringByReplacingOccurrencesOfString: @"," withString: @" "]];
                else
                    [line appendString: [[[o valueForKey: name] description] stringByReplacingOccurrencesOfString: @"," withString: @" "]];
            }
            else
                [line appendString: @"void"];

            [line appendString: @","];
        }
        [line deleteCharactersInRange: NSMakeRange([line length] - 1, 1)];

        [csv appendString: line];
        [csv appendString: @"\n"];
    }

    NSSavePanel *savePanel = [NSSavePanel savePanel];
    [savePanel setAllowedFileTypes:@[@"csv"]];
    savePanel.nameFieldStringValue = filename;

    [savePanel beginWithCompletionHandler:^(NSInteger result) {
        if (result != NSModalResponseOK || !savePanel.URL)
            return;

        [csv writeToURL: [savePanel URL] atomically: YES encoding:NSUTF8StringEncoding error:NULL];
    }];
}

- (IBAction) export:(id) sender
{
    [self exportForTag:[sender tag]];
}

-(id) init
{
    return [super initWithWindowNibName:@"LogWindow"];
}

-(void) awakeFromNib
{
    NSWindow *win = [self window];
    [win setFrameAutosaveName:@"LogWindow"];
    [win setTitle:NSLocalizedString(@"Network Logs", nil)];
    [win setMinSize:NSMakeSize(740, 420)];

    _swiftBridge = [[HorosLogWindowBridge alloc] init];
    __weak LogWindowController *weakSelf = self;
    _swiftBridge.onRefresh = ^{
        [weakSelf syncSwiftUILogs];
    };
    _swiftBridge.onExportCSV = ^(NSInteger tag) {
        [weakSelf exportForTag:tag];
    };
    _swiftBridge.onActivateNetworkLogs = ^{
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"NETWORKLOGS"];
        [[BrowserController currentBrowser] setNetworkLogs];
        [weakSelf syncSwiftUILogs];
    };

    NSView *hostedView = _swiftBridge.view;
    hostedView.frame = win.contentView.bounds;
    hostedView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [win setContentView:hostedView];

    if (!_observingControllers) {
        _observingControllers = YES;
        for (NSArrayController *ac in @[receive ?: [NSNull null], send ?: [NSNull null], move ?: [NSNull null], web ?: [NSNull null]]) {
            if ([ac isKindOfClass:[NSArrayController class]]) {
                [ac addObserver:self forKeyPath:@"arrangedObjects" options:0 context:&kHorosLogArrayObservingContext];
            }
        }
    }

    [self scheduleSyncLogs];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (context == &kHorosLogArrayObservingContext) {
        [self scheduleSyncLogs];
        return;
    }
    [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

- (void) dealloc
{
    NSLog(@"LogWindowController dealloc");
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    if (_observingControllers) {
        for (NSArrayController *ac in @[receive ?: [NSNull null], send ?: [NSNull null], move ?: [NSNull null], web ?: [NSNull null]]) {
            if ([ac isKindOfClass:[NSArrayController class]]) {
                @try {
                    [ac removeObserver:self forKeyPath:@"arrangedObjects" context:&kHorosLogArrayObservingContext];
                } @catch (NSException *e) {
                    (void)e;
                }
            }
        }
        _observingControllers = NO;
    }
    _swiftBridge.onRefresh = nil;
    _swiftBridge.onExportCSV = nil;
    _swiftBridge.onActivateNetworkLogs = nil;
    [_swiftBridge release];
    [super dealloc];
}

-(IBAction) showWindow:(id) sender
{
    [super showWindow: sender];
    [self syncSwiftUILogs];
}

@end
