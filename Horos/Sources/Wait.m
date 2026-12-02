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

#import "WaitRendering.h"
#import "Wait.h"
#import "SendController.h"
#import "NSWindow+N2.h"
#import "Horos-Swift.h"

@interface Wait ()
{
    HorosProgressPanelBridge *_swiftBridge;
    NSProgressIndicator *_backingProgress;
}
@end

@implementation Wait

- (void)syncProgressToSwiftUI
{
    if (!_swiftBridge || !progress) return;
    [_swiftBridge setProgressWithValue:[progress doubleValue]
                              maxValue:MAX(1.0, [progress maxValue])
                         indeterminate:[progress isIndeterminate]];
}

- (void) showWindow: (id) sender
{
    [self syncProgressToSwiftUI];

    NSMutableArray *winList = [NSMutableArray array];
    for (NSWindow *w in [NSApp windows])
    {
        if ([w isVisible] && ([[w windowController] isKindOfClass:[WaitRendering class]] || [[w windowController] isKindOfClass:[Wait class]]))
            [winList addObject:[w windowController]];
    }
    [[self window] center];
    [[self window] setFrameTopLeftPoint:NSMakePoint([[self window] frame].origin.x,
                                                    [[self window] frame].origin.y - [winList count] * (10 + [[self window] frame].size.height))];

    [super showWindow: sender];
    [[self window] makeKeyAndOrderFront: sender];
    [[self window] setDelegate: self];

    [[self window] display];
    [[self window] flushWindow];
    [[self window] makeKeyAndOrderFront: sender];

    displayedTime = [NSDate timeIntervalSinceReferenceDate];
    aborted = NO;
}

- (void) close
{
    while ([NSDate timeIntervalSinceReferenceDate] - displayedTime < 0.5)
        [NSThread sleepForTimeInterval:0.5];

    [[self window] orderOut:self];

    if (session != nil)
        [NSApp endModalSession:session];
    session = nil;
}

- (void) dealloc
{
    [self close];

    _swiftBridge.onCancel = nil;
    [_swiftBridge release];
    [_backingProgress release];
    [startTime release];
    startTime = nil;

    [super dealloc];
}

- (void)incrementBy:(double)delta
{
    long hours, minutes, seconds;
    NSTimeInterval thisTime = [NSDate timeIntervalSinceReferenceDate];

    if ([progress doubleValue] != 0)
    {
        NSTimeInterval fullWork, intervalElapsed = -[startTime timeIntervalSinceNow];

        if (intervalElapsed > 1)
        {
            if (thisTime - lastTimeFrame > 1.0 && thisTime - firstTime > 10.0)
            {
                lastTimeFrame = thisTime;

                fullWork = (intervalElapsed * ([progress maxValue] - [progress minValue])) / [progress doubleValue];
                fullWork -= intervalElapsed;

                hours = fullWork;
                hours /= (60*60);
                minutes = fullWork;
                minutes -= hours*60*60;
                minutes /= 60;
                seconds = fullWork;
                seconds -= hours*60*60 + minutes*60;

                NSString *eta = [NSString stringWithFormat:NSLocalizedString(@"Estimated remaining time: %2.2d:%2.2d:%2.2d", nil), (int)hours, (int)minutes, (int)seconds];
                [_swiftBridge setDetailText:eta];
            }
        }
    }
    else
    {
        startTime = [[NSDate date] retain];

        if (openSession)
            session = [NSApp beginModalSessionForWindow:[self window]];
    }

    [progress incrementBy:delta];
    [self syncProgressToSwiftUI];

    if (thisTime - lastTimeFrameUpdate > 1.0)
    {
        lastTimeFrameUpdate = thisTime;
        [[self window] displayIfNeeded];

        if (session)
            [NSApp runModalSession:session];
    }
}

- (void) setElapsedString :(NSString*) str
{
    [_swiftBridge setDetailText:(str ?: @"")];
    [[self window] displayIfNeeded];
}

-(id) initWithString:(NSString*) str :(BOOL) useSession
{
    self = [super initWithWindowNibName:@"Wait"];
    if (!self) return nil;

    NSWindow *win = [self window];
    [win setAnimationBehavior:NSWindowAnimationBehaviorNone];
    [win setLevel:NSModalPanelWindowLevel];
    [win setContentSize:NSMakeSize(380, 112)];
    [win center];

    // Keep the nib's NSProgressIndicator alive for callers querying [wait progress]
    _backingProgress = [progress retain];
    if (!_backingProgress) {
        _backingProgress = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(0, 0, 200, 16)];
        progress = _backingProgress;
    }

    _swiftBridge = [[HorosProgressPanelBridge alloc] initWithMessage:(str ?: NSLocalizedString(@"Working...", nil))
                                                       indeterminate:[progress isIndeterminate]];
    __weak Wait *weakSelf = self;
    _swiftBridge.onCancel = ^{
        [weakSelf abortButton:nil];
    };

    NSView *hostedView = _swiftBridge.view;
    hostedView.frame = win.contentView.bounds;
    hostedView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [win setContentView:hostedView];

    startTime = nil;
    lastTimeFrame = 0;
    lastTimeFrameUpdate = 0;
    session = nil;
    cancel = NO;
    aborted = NO;
    openSession = useSession;
    _target = nil;
    firstTime = [NSDate timeIntervalSinceReferenceDate];
    displayedTime = [NSDate timeIntervalSinceReferenceDate];

    return self;
}

-(id) initWithString:(NSString*) str
{
    return [self initWithString:str :YES];
}

-(void) setHide :(BOOL) val
{
    [[self window] setCanHide:val];
}

-(void) setCancel :(BOOL) val
{
    cancel = val;
    [_swiftBridge setShowsCancel:val];
    [[self window] displayIfNeeded];
}

- (NSProgressIndicator*) progress
{
    return progress;
}

-(IBAction) abortButton: (id) sender
{
    aborted = YES;
    [NSApp stopModal];
}

-(BOOL) aborted
{
    return aborted;
}
@end
