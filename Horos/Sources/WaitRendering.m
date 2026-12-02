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
#import "Horos-Swift.h"

@interface WaitRendering ()
{
    HorosProgressPanelBridge *_swiftBridge;
}
@end

@implementation WaitRendering

- (void) showWindow: (id) sender
{
    NSMutableArray *winList = [NSMutableArray array];

    for (NSWindow *w in [NSApp windows])
    {
        if ([w isVisible] && ([[w windowController] isKindOfClass:[WaitRendering class]] || [[w windowController] isKindOfClass:[Wait class]]))
            [winList addObject:[w windowController]];
    }

    if ([winList count])
    {
        [[self window] center];
        [[self window] setFrame:NSMakeRect([[self window] frame].origin.x,
                                           [[self window] frame].origin.y - [winList count] * (5 + [[self window] frame].size.height),
                                           [[self window] frame].size.width,
                                           [[self window] frame].size.height)
                        display:NO];
    }
    [super showWindow: sender];
    [[self window] makeKeyAndOrderFront: sender];

    [self run];

    [[self window] display];
    [[self window] flushWindow];
    [[self window] makeKeyAndOrderFront: sender];

    displayedTime = [NSDate timeIntervalSinceReferenceDate];
}

- (void) setCancel:(BOOL) c
{
    supportCancel = c;
    [_swiftBridge setShowsCancel:c];
    if (!c) {
        [_swiftBridge setDetailText:@""];
        [_swiftBridge setSecondaryDetailText:@""];
    }
    [[self window] displayIfNeeded];
}

- (void) close
{
    while ([NSDate timeIntervalSinceReferenceDate] - displayedTime < 0.1)
        [NSThread sleepForTimeInterval:0.05];

    [[self window] orderOut:self];

    if (session != nil)
    {
        [NSApp endModalSession:session];
        session = nil;
    }
}

-(void) end
{
    if (startTime == nil) return;

    [self close];

    if (aborted == NO && supportCancel == YES)
    {
        lastDuration = -[startTime timeIntervalSinceNow];
    }

    [startTime release];
    startTime = nil;

    stop = YES;
}

-(void) resetLastDuration
{
    lastDuration = 0;
}

-(void) start
{
    if (startTime == nil)
    {
        aborted = NO;
        stop = NO;

        lastTimeFrame = 0;
        startTime = [[NSDate date] retain];

        if (lastDuration != 0)
        {
            long hours, minutes, seconds;
            hours = lastDuration;
            hours /= (60*60);
            minutes = lastDuration;
            minutes -= hours*60*60;
            minutes /= 60;
            seconds = lastDuration;
            seconds -= hours*60*60 + minutes*60;

            [_swiftBridge setSecondaryDetailText:[NSString stringWithFormat:NSLocalizedString(@"Last Duration: %2.2ld:%2.2ld:%2.2ld", nil), hours, minutes, seconds]];
        }
        else
        {
            [_swiftBridge setSecondaryDetailText:@""];
        }

        [self showWindow: self];
    }
}

-(BOOL) aborted
{
    return aborted;
}

-(BOOL) run
{
    if (stop) return NO;
    if (startTime == nil) return YES;

    if (supportCancel)
    {
        NSTimeInterval thisTime = [NSDate timeIntervalSinceReferenceDate];

        if (session == nil)
            session = [NSApp beginModalSessionForWindow:[self window]];

        [NSApp runModalSession:session];

        if (thisTime - lastTimeFrame > 1.0)
        {
            NSTimeInterval elapsedTime;
            long hours, minutes, seconds;

            lastTimeFrame = thisTime;
            elapsedTime = -[startTime timeIntervalSinceNow];

            hours = elapsedTime;
            hours /= (60*60);
            minutes = elapsedTime;
            minutes -= hours*60*60;
            minutes /= 60;
            seconds = elapsedTime;
            seconds -= hours*60*60 + minutes*60;

            [_swiftBridge setDetailText:[NSString stringWithFormat:NSLocalizedString(@"Elapsed Time: %2.2ld:%2.2ld:%2.2ld", nil), hours, minutes, seconds]];
        }
    }

    return YES;
}

- (void) dealloc
{
    [self close];

    _swiftBridge.onCancel = nil;
    [_swiftBridge release];
    [string release];
    string = nil;
    [startTime release];
    startTime = nil;

    [super dealloc];
}

- (void) setString:(NSString*) str
{
    if (string != str)
    {
        [string release];
        string = [str retain];
    }
    [_swiftBridge setMessage:(string ?: @"")];
    [[self window] displayIfNeeded];
}

-(void) windowDidLoad
{
    [super windowDidLoad];

    NSWindow *win = [self window];
    [win setContentSize:NSMakeSize(380, 108)];
    [win center];

    _swiftBridge = [[HorosProgressPanelBridge alloc] initWithMessage:(string ?: NSLocalizedString(@"Rendering...", nil))
                                                       indeterminate:YES];
    __weak WaitRendering *weakSelf = self;
    _swiftBridge.onCancel = ^{
        [weakSelf abort:nil];
    };

    NSView *hostedView = _swiftBridge.view;
    hostedView.frame = win.contentView.bounds;
    hostedView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [win setContentView:hostedView];
}

-(id) init:(NSString*) str
{
    self = [super initWithWindowNibName:@"WaitRendering"];
    if (!self) return nil;

    string = [str retain];
    session = nil;
    supportCancel = NO;
    lastDuration = 0;
    startTime = nil;
    displayedTime = [NSDate timeIntervalSinceReferenceDate];

    [[self window] setAnimationBehavior:NSWindowAnimationBehaviorNone];
    [[self window] setLevel:NSModalPanelWindowLevel];

    return self;
}

- (void) setCancelDelegate:(id) object
{
    cancelDelegate = object;
}

- (IBAction) abort:(id) sender
{
    stop = YES;
    aborted = YES;

    [cancelDelegate abort: self];
}

@end
