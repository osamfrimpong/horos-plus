//
//  HorosAISegmentationController.mm
//  Horos
//
//  MONAI / DICOM-SEG AI Segmentation sidecar client, DICOM-SEG overlay loader,
//  and local HU threshold segmentation panel.
//

#import "HorosAISegmentationController.h"
#import "HorosDicomWebClient.h"
#import "HorosUITheme.h"
#import "ViewerController.h"
#import "DCMView.h"
#import "DCMPix.h"
#import "ROI.h"
#import "DicomStudy.h"
#import "DicomSeries.h"
#import "DicomImage.h"
#import "Notifications.h"

#include "osconfig.h"
#include "dcfilefo.h"
#include "dcdatset.h"
#include "dcdeftag.h"
#include "dcsequen.h"
#include "dcitem.h"

static NSString * const kAISegURLKey = @"HorosAISegmentationURL";
static NSString * const kAISegAPIKey = @"HorosAISegmentationAPIKey";

@interface HorosAISegmentationController ()
{
    ViewerController *_viewer;
    NSTextField *_apiURLField;
    NSSecureTextField *_apiKeyField;
    NSPopUpButton *_organPopup;
    NSButton *_runButton;
    NSButton *_cancelButton;
    NSProgressIndicator *_progressBar;
    NSTextField *_statusLabel;
    NSTextField *_minHUField;
    NSTextField *_maxHUField;
    BOOL _cancelled;
    NSString *_activeJobID;
}
@end

@implementation HorosAISegmentationController

static HorosAISegmentationController *gSharedAISegController = nil;

+ (HorosAISegmentationController *)sharedController
{
    if (!gSharedAISegController)
        gSharedAISegController = [[HorosAISegmentationController alloc] init];
    return gSharedAISegController;
}

- (id)init
{
    NSPanel *panel = [[[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 440, 360)
                                                 styleMask:(NSWindowStyleMaskTitled |
                                                            NSWindowStyleMaskClosable |
                                                            NSWindowStyleMaskUtilityWindow)
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    [panel setTitle:NSLocalizedString(@"AI & Threshold Segmentation", nil)];
    [panel setFloatingPanel:YES];
    [panel center];

    self = [super initWithWindow:panel];
    if (self)
    {
        [self buildUI];
        [HorosUITheme applyToWindow:panel];
    }
    return self;
}

- (void)dealloc
{
    [_activeJobID release];
    [super dealloc];
}

- (NSTextField *)label:(NSString *)text frame:(NSRect)frame bold:(BOOL)bold
{
    NSTextField *lbl = [[[NSTextField alloc] initWithFrame:frame] autorelease];
    [lbl setStringValue:text];
    [lbl setEditable:NO];
    [lbl setSelectable:NO];
    [lbl setBezeled:NO];
    [lbl setDrawsBackground:NO];
    [lbl setFont:bold ? [NSFont boldSystemFontOfSize:11] : [NSFont systemFontOfSize:11]];
    return lbl;
}

- (void)buildUI
{
    NSView *root = [[self window] contentView];
    CGFloat W = NSWidth(root.bounds);
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];

    [root addSubview:[self label:@"MONAI / DICOM-SEG Sidecar" frame:NSMakeRect(16, 326, 260, 18) bold:YES]];

    [root addSubview:[self label:@"API URL:" frame:NSMakeRect(16, 296, 66, 18) bold:NO]];
    _apiURLField = [[[NSTextField alloc] initWithFrame:NSMakeRect(86, 294, W - 166, 22)] autorelease];
    [_apiURLField setStringValue:[d stringForKey:kAISegURLKey] ?: @"http://127.0.0.1:8001"];
    [_apiURLField setFont:[NSFont systemFontOfSize:11]];
    [root addSubview:_apiURLField];

    NSButton *healthBtn = [[[NSButton alloc] initWithFrame:NSMakeRect(W - 74, 292, 58, 26)] autorelease];
    [healthBtn setBezelStyle:NSBezelStyleRounded];
    [healthBtn setTitle:@"Check"];
    [healthBtn setTarget:self];
    [healthBtn setAction:@selector(checkSidecarHealth:)];
    [root addSubview:healthBtn];

    [root addSubview:[self label:@"API Key:" frame:NSMakeRect(16, 264, 66, 18) bold:NO]];
    _apiKeyField = [[[NSSecureTextField alloc] initWithFrame:NSMakeRect(86, 262, W - 102, 22)] autorelease];
    [_apiKeyField setStringValue:[d stringForKey:kAISegAPIKey] ?: @""];
    [_apiKeyField setPlaceholderString:@"Optional X-API-Key"];
    [_apiKeyField setFont:[NSFont systemFontOfSize:11]];
    [root addSubview:_apiKeyField];

    [root addSubview:[self label:@"Organ:" frame:NSMakeRect(16, 230, 66, 18) bold:NO]];
    _organPopup = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(84, 226, 136, 24) pullsDown:NO] autorelease];
    [_organPopup addItemsWithTitles:@[@"Liver", @"Spleen"]];
    [root addSubview:_organPopup];

    _runButton = [[[NSButton alloc] initWithFrame:NSMakeRect(228, 225, 116, 26)] autorelease];
    [_runButton setBezelStyle:NSBezelStyleRounded];
    [_runButton setTitle:@"Run AI Segment"];
    [_runButton setTarget:self];
    [_runButton setAction:@selector(runAISegmentation:)];
    [root addSubview:_runButton];

    _cancelButton = [[[NSButton alloc] initWithFrame:NSMakeRect(350, 225, 74, 26)] autorelease];
    [_cancelButton setBezelStyle:NSBezelStyleRounded];
    [_cancelButton setTitle:@"Cancel"];
    [_cancelButton setEnabled:NO];
    [_cancelButton setTarget:self];
    [_cancelButton setAction:@selector(cancelJob:)];
    [root addSubview:_cancelButton];

    _progressBar = [[[NSProgressIndicator alloc] initWithFrame:NSMakeRect(16, 198, W - 32, 16)] autorelease];
    [_progressBar setIndeterminate:NO];
    [_progressBar setMinValue:0.0];
    [_progressBar setMaxValue:100.0];
    [_progressBar setDoubleValue:0.0];
    [root addSubview:_progressBar];

    _statusLabel = [self label:@"Ready. Requires a CT series in an open 2D viewer and DICOMweb/Orthanc." frame:NSMakeRect(16, 168, W - 32, 26) bold:NO];
    [_statusLabel setTextColor:[NSColor secondaryLabelColor]];
    [[_statusLabel cell] setWraps:YES];
    [root addSubview:_statusLabel];

    NSBox *sep = [[[NSBox alloc] initWithFrame:NSMakeRect(16, 154, W - 32, 1)] autorelease];
    [sep setBoxType:NSBoxSeparator];
    [root addSubview:sep];

    // Local HU Threshold Segmentation + Local DICOM-SEG Import
    [root addSubview:[self label:@"Local Threshold Segmentation (Current Slice / DICOM-SEG)" frame:NSMakeRect(16, 128, W - 32, 18) bold:YES]];

    [root addSubview:[self label:@"Min HU:" frame:NSMakeRect(16, 96, 54, 18) bold:NO]];
    _minHUField = [[[NSTextField alloc] initWithFrame:NSMakeRect(72, 94, 72, 22)] autorelease];
    [_minHUField setStringValue:@"30"];
    [_minHUField setFont:[NSFont systemFontOfSize:11]];
    [root addSubview:_minHUField];

    [root addSubview:[self label:@"Max HU:" frame:NSMakeRect(156, 96, 54, 18) bold:NO]];
    _maxHUField = [[[NSTextField alloc] initWithFrame:NSMakeRect(212, 94, 72, 22)] autorelease];
    [_maxHUField setStringValue:@"150"];
    [_maxHUField setFont:[NSFont systemFontOfSize:11]];
    [root addSubview:_maxHUField];

    NSButton *threshBtn = [[[NSButton alloc] initWithFrame:NSMakeRect(294, 92, 130, 26)] autorelease];
    [threshBtn setBezelStyle:NSBezelStyleRounded];
    [threshBtn setTitle:@"Apply Threshold"];
    [threshBtn setTarget:self];
    [threshBtn setAction:@selector(applyThresholdSegmentation:)];
    [root addSubview:threshBtn];

    NSButton *loadSegBtn = [[[NSButton alloc] initWithFrame:NSMakeRect(16, 52, 196, 26)] autorelease];
    [loadSegBtn setBezelStyle:NSBezelStyleRounded];
    [loadSegBtn setTitle:@"Load Local DICOM-SEG..."];
    [loadSegBtn setTarget:self];
    [loadSegBtn setAction:@selector(loadLocalDICOMSEG:)];
    [root addSubview:loadSegBtn];

    NSTextField *note = [self label:@"Overlays are imported as editable Horos Brush ROIs." frame:NSMakeRect(16, 18, W - 32, 18) bold:NO];
    [note setTextColor:[NSColor secondaryLabelColor]];
    [root addSubview:note];
}

- (ViewerController *)resolveViewer
{
    NSArray *viewers = [ViewerController getDisplayed2DViewers];
    if (_viewer && [viewers containsObject:_viewer])
        return _viewer;
    _viewer = [viewers firstObject];
    return _viewer;
}

- (void)showPanelForViewer:(ViewerController *)viewer
{
    if (viewer)
        _viewer = viewer;
    [self showWindow:nil];
    [[self window] makeKeyAndOrderFront:nil];
}

- (NSString *)normalizedAPIURL
{
    NSString *s = [[_apiURLField stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while ([s hasSuffix:@"/"])
        s = [s substringToIndex:s.length - 1];
    [[NSUserDefaults standardUserDefaults] setObject:s forKey:kAISegURLKey];
    [[NSUserDefaults standardUserDefaults] setObject:[_apiKeyField stringValue] ?: @"" forKey:kAISegAPIKey];
    return s;
}

- (NSMutableURLRequest *)requestForEndpoint:(NSString *)endpoint method:(NSString *)method
{
    NSString *base = [self normalizedAPIURL];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@%@", base, endpoint]];
    if (!url)
        return nil;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:30.0];
    [req setHTTPMethod:method];
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    NSString *key = [_apiKeyField stringValue];
    if (key.length)
        [req setValue:key forHTTPHeaderField:@"X-API-Key"];
    return req;
}

- (IBAction)checkSidecarHealth:(id)sender
{
    NSMutableURLRequest *req = [self requestForEndpoint:@"/health" method:@"GET"];
    if (!req)
    {
        [_statusLabel setStringValue:@"Invalid AI API URL."];
        return;
    }
    [_statusLabel setStringValue:@"Checking AI sidecar health..."];
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        NSString *msg = nil;
        if (error)
            msg = error.localizedDescription;
        else if (http.statusCode >= 200 && http.statusCode < 300)
            msg = [NSString stringWithFormat:@"Sidecar healthy (HTTP %ld).", (long)http.statusCode];
        else
            msg = [NSString stringWithFormat:@"Sidecar returned HTTP %ld.", (long)http.statusCode];

        dispatch_async(dispatch_get_main_queue(), ^{
            [_statusLabel setStringValue:msg ?: @"Checked."];
        });
    }];
    [task resume];
}

- (IBAction)cancelJob:(id)sender
{
    _cancelled = YES;
    [_runButton setEnabled:YES];
    [_cancelButton setEnabled:NO];
    [_statusLabel setStringValue:@"Segmentation polling cancelled."];
}

- (IBAction)runAISegmentation:(id)sender
{
    ViewerController *viewer = [self resolveViewer];
    if (!viewer)
    {
        [_statusLabel setStringValue:@"Open a CT series in a 2D viewer first."];
        return;
    }

    NSString *studyUID = viewer.currentStudy.studyInstanceUID;
    NSString *seriesUID = viewer.currentSeries.seriesDICOMUID;
    if (!studyUID.length || !seriesUID.length)
    {
        [_statusLabel setStringValue:@"Active viewer is missing Study/Series Instance UIDs."];
        return;
    }

    NSString *organ = [[_organPopup titleOfSelectedItem] lowercaseString];
    NSMutableURLRequest *req = [self requestForEndpoint:[NSString stringWithFormat:@"/api/segment/%@", organ] method:@"POST"];
    if (!req)
    {
        [_statusLabel setStringValue:@"Invalid AI API URL."];
        return;
    }

    NSDictionary *bodyObj = @{
        @"study_instance_uid": studyUID,
        @"series_instance_uid": seriesUID,
    };
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setHTTPBody:[NSJSONSerialization dataWithJSONObject:bodyObj options:0 error:nil]];

    _cancelled = NO;
    [_runButton setEnabled:NO];
    [_cancelButton setEnabled:YES];
    [_progressBar setDoubleValue:5.0];
    [_statusLabel setStringValue:[NSString stringWithFormat:@"Submitting %@ segmentation job...", organ]];

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if (error || http.statusCode < 200 || http.statusCode >= 300 || !data.length)
        {
            NSString *msg = error ? error.localizedDescription : [NSString stringWithFormat:@"AI service returned HTTP %ld.", (long)http.statusCode];
            dispatch_async(dispatch_get_main_queue(), ^{
                [_runButton setEnabled:YES];
                [_cancelButton setEnabled:NO];
                [_statusLabel setStringValue:msg];
            });
            return;
        }

        NSDictionary *job = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *jobID = [job objectForKey:@"id"];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!jobID.length)
            {
                [_runButton setEnabled:YES];
                [_cancelButton setEnabled:NO];
                [_statusLabel setStringValue:@"Invalid job response from AI service."];
                return;
            }
            [_activeJobID release];
            _activeJobID = [jobID copy];
            [self pollJobID:jobID studyUID:studyUID organ:organ viewer:viewer];
        });
    }];
    [task resume];
}

- (void)pollJobID:(NSString *)jobID studyUID:(NSString *)studyUID organ:(NSString *)organ viewer:(ViewerController *)viewer
{
    if (_cancelled)
        return;

    NSMutableURLRequest *req = [self requestForEndpoint:[NSString stringWithFormat:@"/api/jobs/%@", jobID] method:@"GET"];
    if (!req)
        return;

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (_cancelled)
            return;
        if (error || !data.length)
        {
            dispatch_async(dispatch_get_main_queue(), ^{
                [_runButton setEnabled:YES];
                [_cancelButton setEnabled:NO];
                [_statusLabel setStringValue:error.localizedDescription ?: @"Job polling failed."];
            });
            return;
        }

        NSDictionary *job = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *status = [job objectForKey:@"status"];
        double progress = [[job objectForKey:@"progress"] doubleValue];
        NSString *message = [job objectForKey:@"message"] ?: status ?: @"Working...";

        dispatch_async(dispatch_get_main_queue(), ^{
            [_progressBar setDoubleValue:MAX(5.0, MIN(100.0, progress))];
            [_statusLabel setStringValue:message];

            if ([status isEqualToString:@"queued"] || [status isEqualToString:@"running"])
            {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [self pollJobID:jobID studyUID:studyUID organ:organ viewer:viewer];
                });
            }
            else if ([status isEqualToString:@"succeeded"])
            {
                NSDictionary *result = [job objectForKey:@"result"];
                NSString *segSeriesUID = [result objectForKey:@"segmentation_series_instance_uid"];
                BOOL researchOnly = [[result objectForKey:@"research_only"] boolValue];
                NSString *label = [NSString stringWithFormat:@"AI %@%@", [organ capitalizedString], researchOnly ? @" (Research)" : @""];

                if (!segSeriesUID.length)
                {
                    [_runButton setEnabled:YES];
                    [_cancelButton setEnabled:NO];
                    [_statusLabel setStringValue:@"Job succeeded but returned no DICOM-SEG series UID."];
                    return;
                }

                [_statusLabel setStringValue:@"Downloading DICOM-SEG overlay via WADO-RS..."];
                HorosDicomWebClient *web = [HorosDicomWebClient clientFromUserDefaults];
                NSString *tmpDir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"HorosAISeg-%@", jobID]];
                [web retrieveSeriesForStudyUID:studyUID seriesUID:segSeriesUID toDirectory:tmpDir completion:^(NSArray *downloadedPaths, NSError *dlErr) {
                    [_runButton setEnabled:YES];
                    [_cancelButton setEnabled:NO];
                    if (dlErr || !downloadedPaths.count)
                    {
                        [_statusLabel setStringValue:dlErr.localizedDescription ?: @"Failed to download DICOM-SEG."];
                        return;
                    }
                    NSUInteger loaded = 0;
                    for (NSString *segFile in downloadedPaths)
                        loaded += [self loadDICOMSEGFileAtPath:segFile intoViewer:viewer labelName:label];
                    [[NSFileManager defaultManager] removeItemAtPath:tmpDir error:nil];
                    [_progressBar setDoubleValue:100.0];
                    [_statusLabel setStringValue:[NSString stringWithFormat:@"Loaded %lu %@ slice overlay(s).", (unsigned long)loaded, label]];
                }];
            }
            else
            {
                NSString *errMsg = [job objectForKey:@"error"] ?: message ?: @"Segmentation failed.";
                [_runButton setEnabled:YES];
                [_cancelButton setEnabled:NO];
                [_statusLabel setStringValue:errMsg];
            }
        });
    }];
    [task resume];
}

- (IBAction)loadLocalDICOMSEG:(id)sender
{
    ViewerController *viewer = [self resolveViewer];
    if (!viewer)
    {
        [_statusLabel setStringValue:@"Open a target 2D viewer first."];
        return;
    }

    NSOpenPanel *panel = [NSOpenPanel openPanel];
    [panel setTitle:NSLocalizedString(@"Load DICOM-SEG Overlay", nil)];
    [panel setAllowsMultipleSelection:NO];
    [panel setCanChooseFiles:YES];
    [panel setCanChooseDirectories:NO];

    [panel beginSheetModalForWindow:[self window] completionHandler:^(NSInteger result) {
        if (result != NSModalResponseOK || !panel.URL)
            return;
        NSUInteger count = [self loadDICOMSEGFileAtPath:panel.URL.path intoViewer:viewer labelName:@"DICOM-SEG"];
        [_statusLabel setStringValue:[NSString stringWithFormat:@"Loaded %lu segmentation slice overlay(s).", (unsigned long)count]];
    }];
}

- (NSUInteger)loadDICOMSEGFileAtPath:(NSString *)segPath
                          intoViewer:(ViewerController *)viewer
                           labelName:(NSString *)labelName
{
    if (!segPath.length || !viewer)
        return 0;

    DcmFileFormat ff;
    if (ff.loadFile([segPath UTF8String]).bad())
        return 0;

    DcmDataset *ds = ff.getDataset();
    Uint16 rows = 0, cols = 0, bitsAllocated = 0;
    ds->findAndGetUint16(DCM_Rows, rows);
    ds->findAndGetUint16(DCM_Columns, cols);
    ds->findAndGetUint16(DCM_BitsAllocated, bitsAllocated);
    Sint32 numFrames = 1;
    ds->findAndGetSint32(DCM_NumberOfFrames, numFrames);
    if (numFrames < 1) numFrames = 1;

    const Uint8 *pixelBytes = NULL;
    unsigned int pixelByteCount = 0;
    if (ds->findAndGetUint8Array(DCM_PixelData, pixelBytes, &pixelByteCount).bad() || !pixelBytes || rows == 0 || cols == 0)
        return 0;

    NSArray *pixArray = [viewer pixList];
    NSArray *fileArray = [viewer fileList];
    NSMutableArray *roiSeries = [viewer roiList];
    if (!pixArray.count)
        return 0;

    // Build SOPInstanceUID -> sliceIndex lookup
    NSMutableDictionary *sopToSlice = [NSMutableDictionary dictionary];
    for (NSUInteger s = 0; s < fileArray.count; s++)
    {
        DicomImage *img = [fileArray objectAtIndex:s];
        if (img.sopInstanceUID.length)
            [sopToSlice setObject:@(s) forKey:img.sopInstanceUID];
    }

    DcmSequenceOfItems *perFrameSeq = NULL;
    ds->findAndGetSequence(DCM_PerFrameFunctionalGroupsSequence, perFrameSeq);

    NSUInteger framePixels = (NSUInteger)rows * (NSUInteger)cols;
    NSUInteger createdCount = 0;
    [viewer addToUndoQueue:@"roi"];

    for (Sint32 f = 0; f < numFrames; f++)
    {
        NSInteger targetSlice = (f < (Sint32)pixArray.count) ? f : -1;
        if (perFrameSeq && (unsigned long)f < perFrameSeq->card())
        {
            DcmItem *fgItem = perFrameSeq->getItem((unsigned long)f);
            DcmSequenceOfItems *derivSeq = NULL;
            if (fgItem && fgItem->findAndGetSequence(DCM_DerivationImageSequence, derivSeq).good() && derivSeq->card() > 0)
            {
                DcmItem *derivItem = derivSeq->getItem(0);
                DcmSequenceOfItems *srcSeq = NULL;
                if (derivItem && derivItem->findAndGetSequence(DCM_SourceImageSequence, srcSeq).good() && srcSeq->card() > 0)
                {
                    const char *refUID = NULL;
                    if (srcSeq->getItem(0)->findAndGetString(DCM_ReferencedSOPInstanceUID, refUID).good() && refUID)
                    {
                        NSNumber *idx = [sopToSlice objectForKey:[NSString stringWithUTF8String:refUID]];
                        if (idx) targetSlice = [idx integerValue];
                    }
                }
            }
        }

        if (targetSlice < 0 || targetSlice >= (NSInteger)pixArray.count)
            continue;

        // Decode frame mask & find tight bounding box
        int minX = cols, minY = rows, maxX = -1, maxY = -1;
        unsigned char *fullMask = (unsigned char *)calloc(framePixels, 1);
        if (!fullMask)
            continue;

        for (NSUInteger p = 0; p < framePixels; p++)
        {
            BOOL fg = NO;
            if (bitsAllocated == 1)
            {
                NSUInteger bitIdx = (NSUInteger)f * framePixels + p;
                NSUInteger byteIdx = bitIdx >> 3;
                if (byteIdx < pixelByteCount)
                    fg = ((pixelBytes[byteIdx] >> (bitIdx & 7)) & 1) != 0;
            }
            else
            {
                NSUInteger byteIdx = (NSUInteger)f * framePixels + p;
                if (byteIdx < pixelByteCount)
                    fg = (pixelBytes[byteIdx] != 0);
            }
            if (fg)
            {
                fullMask[p] = 0xFF;
                int x = (int)(p % cols);
                int y = (int)(p / cols);
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
                if (y < minY) minY = y;
                if (y > maxY) maxY = y;
            }
        }

        if (maxX >= minX && maxY >= minY)
        {
            int bw = maxX - minX + 1;
            int bh = maxY - minY + 1;
            unsigned char *cropped = (unsigned char *)calloc((size_t)bw * (size_t)bh, 1);
            if (cropped)
            {
                for (int y = 0; y < bh; y++)
                    memcpy(cropped + (size_t)y * bw, fullMask + (size_t)(minY + y) * cols + minX, (size_t)bw);

                DCMPix *pix = [pixArray objectAtIndex:targetSlice];
                ROI *brushROI = [[[ROI alloc] initWithTexture:cropped
                                                    textWidth:bw
                                                   textHeight:bh
                                                     textName:(labelName.length ? labelName : @"AI Segmentation")
                                                    positionX:minX
                                                    positionY:minY
                                                     spacingX:pix.pixelSpacingX
                                                     spacingY:pix.pixelSpacingY
                                                  imageOrigin:[DCMPix originCorrectedAccordingToOrientation:pix]] autorelease];
                free(cropped);
                RGBColor c = { 8400, 54000, 40000 }; // Emerald-cyan overlay
                [brushROI setColor:c];
                [brushROI setOpacity:0.45f];
                [brushROI setCurView:[viewer imageView]];
                [[roiSeries objectAtIndex:targetSlice] addObject:brushROI];
                createdCount++;
            }
        }
        free(fullMask);
    }

    if (createdCount > 0)
    {
        [[viewer imageView] setNeedsDisplay:YES];
        [[NSNotificationCenter defaultCenter] postNotificationName:OsirixROIChangeNotification object:nil userInfo:nil];
    }
    return createdCount;
}

- (IBAction)applyThresholdSegmentation:(id)sender
{
    ViewerController *viewer = [self resolveViewer];
    if (!viewer)
    {
        [_statusLabel setStringValue:@"Open a 2D viewer first."];
        return;
    }

    DCMPix *pix = [[viewer imageView] curDCM];
    if (!pix || pix.isRGB || !pix.fImage)
    {
        [_statusLabel setStringValue:@"Threshold segmentation requires a grayscale CT/MR slice."];
        return;
    }

    float minV = [_minHUField floatValue];
    float maxV = [_maxHUField floatValue];
    if (minV > maxV) { float t = minV; minV = maxV; maxV = t; }

    int w = (int)pix.pwidth;
    int h = (int)pix.pheight;
    float *src = pix.fImage;
    int minX = w, minY = h, maxX = -1, maxY = -1;

    for (int y = 0; y < h; y++)
    {
        for (int x = 0; x < w; x++)
        {
            float v = src[y * w + x];
            if (v >= minV && v <= maxV)
            {
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
                if (y < minY) minY = y;
                if (y > maxY) maxY = y;
            }
        }
    }

    if (maxX < minX || maxY < minY)
    {
        [_statusLabel setStringValue:@"No pixels matched the selected HU threshold range."];
        return;
    }

    int bw = maxX - minX + 1;
    int bh = maxY - minY + 1;
    unsigned char *mask = (unsigned char *)calloc((size_t)bw * (size_t)bh, 1);
    if (!mask)
        return;

    for (int y = 0; y < bh; y++)
    {
        for (int x = 0; x < bw; x++)
        {
            float v = src[(minY + y) * w + (minX + x)];
            if (v >= minV && v <= maxV)
                mask[y * bw + x] = 0xFF;
        }
    }

    [viewer addToUndoQueue:@"roi"];
    NSString *roiName = [NSString stringWithFormat:@"Threshold [%.0f..%.0f]", minV, maxV];
    ROI *brushROI = [[[ROI alloc] initWithTexture:mask
                                        textWidth:bw
                                       textHeight:bh
                                         textName:roiName
                                        positionX:minX
                                        positionY:minY
                                         spacingX:pix.pixelSpacingX
                                         spacingY:pix.pixelSpacingY
                                      imageOrigin:[DCMPix originCorrectedAccordingToOrientation:pix]] autorelease];
    free(mask);
    RGBColor c = { 62000, 40000, 4000 }; // Warm amber overlay
    [brushROI setColor:c];
    [brushROI setOpacity:0.45f];
    [brushROI setCurView:[viewer imageView]];
    [[[viewer imageView] curRoiList] addObject:brushROI];
    [[viewer imageView] setNeedsDisplay:YES];
    [[NSNotificationCenter defaultCenter] postNotificationName:OsirixAddROINotification object:[viewer imageView] userInfo:@{@"ROI": brushROI}];
    [_statusLabel setStringValue:[NSString stringWithFormat:@"Created %@ brush ROI (%d×%d).", roiName, bw, bh]];
}

@end
