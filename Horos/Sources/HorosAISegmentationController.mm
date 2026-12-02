//
//  HorosAISegmentationController.mm
//  Horos
//
//  MONAI / DICOM-SEG AI Segmentation sidecar client, DICOM-SEG overlay loader,
//  and local HU threshold segmentation panel.
//

#import "HorosAISegmentationController.h"
#import "HorosDicomWebClient.h"
#import "Horos-Swift.h"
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
    HorosAISegmentationBridge *_bridge;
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
    NSPanel *panel = [[[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 480, 470)
                                                 styleMask:(NSWindowStyleMaskTitled |
                                                            NSWindowStyleMaskClosable |
                                                            NSWindowStyleMaskResizable |
                                                            NSWindowStyleMaskUtilityWindow)
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    [panel setTitle:NSLocalizedString(@"AI & Threshold Segmentation", nil)];
    [panel setFloatingPanel:YES];
    [panel setMinSize:NSMakeSize(460, 440)];
    [panel center];

    self = [super initWithWindow:panel];
    if (self)
    {
        NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
        NSString *savedURL = [d stringForKey:kAISegURLKey] ?: @"http://127.0.0.1:8001";
        NSString *savedKey = [d stringForKey:kAISegAPIKey] ?: @"";

        _bridge = [[HorosAISegmentationBridge alloc] initWithApiURL:savedURL apiKey:savedKey];

        __weak HorosAISegmentationController *weakSelf = self;
        _bridge.onCheckHealth = ^(NSString *url, NSString *key) {
            [weakSelf checkSidecarHealthWithURL:url apiKey:key];
        };
        _bridge.onRunAI = ^(NSString *url, NSString *key, NSString *organ) {
            [weakSelf runAISegmentationWithURL:url apiKey:key organ:organ];
        };
        _bridge.onCancelJob = ^{
            [weakSelf cancelJob:nil];
        };
        _bridge.onApplyThreshold = ^(float minV, float maxV) {
            [weakSelf applyThresholdMin:minV max:maxV];
        };
        _bridge.onLoadLocalDICOMSEG = ^{
            [weakSelf loadLocalDICOMSEG:nil];
        };

        NSView *hostedView = _bridge.view;
        hostedView.frame = panel.contentView.bounds;
        hostedView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [panel setContentView:hostedView];
    }
    return self;
}

- (void)dealloc
{
    _bridge.onCheckHealth = nil;
    _bridge.onRunAI = nil;
    _bridge.onCancelJob = nil;
    _bridge.onApplyThreshold = nil;
    _bridge.onLoadLocalDICOMSEG = nil;
    [_bridge release];
    [_activeJobID release];
    [super dealloc];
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

- (NSString *)normalizedAPIURL:(NSString *)rawURL apiKey:(NSString *)apiKey
{
    NSString *s = [(rawURL ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while ([s hasSuffix:@"/"])
        s = [s substringToIndex:s.length - 1];
    [[NSUserDefaults standardUserDefaults] setObject:s forKey:kAISegURLKey];
    [[NSUserDefaults standardUserDefaults] setObject:(apiKey ?: @"") forKey:kAISegAPIKey];
    return s;
}

- (NSMutableURLRequest *)requestForEndpoint:(NSString *)endpoint method:(NSString *)method apiURL:(NSString *)rawURL apiKey:(NSString *)apiKey
{
    NSString *base = [self normalizedAPIURL:rawURL apiKey:apiKey];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"%@%@", base, endpoint]];
    if (!url)
        return nil;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:30.0];
    [req setHTTPMethod:method];
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (apiKey.length)
        [req setValue:apiKey forHTTPHeaderField:@"X-API-Key"];
    return req;
}

- (void)checkSidecarHealthWithURL:(NSString *)url apiKey:(NSString *)apiKey
{
    NSMutableURLRequest *req = [self requestForEndpoint:@"/health" method:@"GET" apiURL:url apiKey:apiKey];
    if (!req)
    {
        [_bridge setStatus:@"Invalid AI API URL."];
        return;
    }
    [_bridge setStatus:@"Checking AI sidecar health..."];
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
            [_bridge setStatus:(msg ?: @"Checked.")];
        });
    }];
    [task resume];
}

- (IBAction)cancelJob:(id)sender
{
    _cancelled = YES;
    [_bridge setRunning:NO progress:0.0];
    [_bridge setStatus:@"Segmentation polling cancelled."];
}

- (void)runAISegmentationWithURL:(NSString *)url apiKey:(NSString *)apiKey organ:(NSString *)organTitle
{
    ViewerController *viewer = [self resolveViewer];
    if (!viewer)
    {
        [_bridge setStatus:@"Open a CT series in a 2D viewer first."];
        return;
    }

    NSString *studyUID = viewer.currentStudy.studyInstanceUID;
    NSString *seriesUID = viewer.currentSeries.seriesDICOMUID;
    if (!studyUID.length || !seriesUID.length)
    {
        [_bridge setStatus:@"Active viewer is missing Study/Series Instance UIDs."];
        return;
    }

    NSString *organ = [(organTitle ?: @"liver") lowercaseString];
    NSMutableURLRequest *req = [self requestForEndpoint:[NSString stringWithFormat:@"/api/segment/%@", organ]
                                                 method:@"POST"
                                                 apiURL:url
                                                 apiKey:apiKey];
    if (!req)
    {
        [_bridge setStatus:@"Invalid AI API URL."];
        return;
    }

    NSDictionary *bodyObj = @{
        @"study_instance_uid": studyUID,
        @"series_instance_uid": seriesUID,
    };
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setHTTPBody:[NSJSONSerialization dataWithJSONObject:bodyObj options:0 error:nil]];

    _cancelled = NO;
    [_bridge setRunning:YES progress:5.0];
    [_bridge setStatus:[NSString stringWithFormat:@"Submitting %@ segmentation job...", organ]];

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if (error || http.statusCode < 200 || http.statusCode >= 300 || !data.length)
        {
            NSString *msg = error ? error.localizedDescription : [NSString stringWithFormat:@"AI service returned HTTP %ld.", (long)http.statusCode];
            dispatch_async(dispatch_get_main_queue(), ^{
                [_bridge setRunning:NO progress:0.0];
                [_bridge setStatus:msg];
            });
            return;
        }

        NSDictionary *job = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *jobID = [job objectForKey:@"id"];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!jobID.length)
            {
                [_bridge setRunning:NO progress:0.0];
                [_bridge setStatus:@"Invalid job response from AI service."];
                return;
            }
            [_activeJobID release];
            _activeJobID = [jobID copy];
            [self pollJobID:jobID studyUID:studyUID organ:organ viewer:viewer apiURL:url apiKey:apiKey];
        });
    }];
    [task resume];
}

- (void)pollJobID:(NSString *)jobID
         studyUID:(NSString *)studyUID
            organ:(NSString *)organ
           viewer:(ViewerController *)viewer
           apiURL:(NSString *)url
           apiKey:(NSString *)apiKey
{
    if (_cancelled)
        return;

    NSMutableURLRequest *req = [self requestForEndpoint:[NSString stringWithFormat:@"/api/jobs/%@", jobID]
                                                 method:@"GET"
                                                 apiURL:url
                                                 apiKey:apiKey];
    if (!req)
        return;

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (_cancelled)
            return;
        if (error || !data.length)
        {
            dispatch_async(dispatch_get_main_queue(), ^{
                [_bridge setRunning:NO progress:0.0];
                [_bridge setStatus:(error.localizedDescription ?: @"Job polling failed.")];
            });
            return;
        }

        NSDictionary *job = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSString *status = [job objectForKey:@"status"];
        double progress = [[job objectForKey:@"progress"] doubleValue];
        NSString *message = [job objectForKey:@"message"] ?: status ?: @"Working...";

        dispatch_async(dispatch_get_main_queue(), ^{
            [_bridge setProgress:MAX(5.0, MIN(100.0, progress))];
            [_bridge setStatus:message];

            if ([status isEqualToString:@"queued"] || [status isEqualToString:@"running"])
            {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    [self pollJobID:jobID studyUID:studyUID organ:organ viewer:viewer apiURL:url apiKey:apiKey];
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
                    [_bridge setRunning:NO progress:0.0];
                    [_bridge setStatus:@"Job succeeded but returned no DICOM-SEG series UID."];
                    return;
                }

                [_bridge setStatus:@"Downloading DICOM-SEG overlay via WADO-RS..."];
                HorosDicomWebClient *web = [HorosDicomWebClient clientFromUserDefaults];
                NSString *tmpDir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"HorosAISeg-%@", jobID]];
                [web retrieveSeriesForStudyUID:studyUID seriesUID:segSeriesUID toDirectory:tmpDir completion:^(NSArray *downloadedPaths, NSError *dlErr) {
                    if (dlErr || !downloadedPaths.count)
                    {
                        [_bridge setRunning:NO progress:0.0];
                        [_bridge setStatus:(dlErr.localizedDescription ?: @"Failed to download DICOM-SEG.")];
                        return;
                    }
                    NSUInteger loaded = 0;
                    for (NSString *segFile in downloadedPaths)
                        loaded += [self loadDICOMSEGFileAtPath:segFile intoViewer:viewer labelName:label];
                    [[NSFileManager defaultManager] removeItemAtPath:tmpDir error:nil];
                    [_bridge setRunning:NO progress:100.0];
                    [_bridge setStatus:[NSString stringWithFormat:@"Loaded %lu %@ slice overlay(s).", (unsigned long)loaded, label]];
                }];
            }
            else
            {
                NSString *errMsg = [job objectForKey:@"error"] ?: message ?: @"Segmentation failed.";
                [_bridge setRunning:NO progress:0.0];
                [_bridge setStatus:errMsg];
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
        [_bridge setStatus:@"Open a target 2D viewer first."];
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
        [_bridge setStatus:[NSString stringWithFormat:@"Loaded %lu segmentation slice overlay(s).", (unsigned long)count]];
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

- (void)applyThresholdMin:(float)minV max:(float)maxV
{
    ViewerController *viewer = [self resolveViewer];
    if (!viewer)
    {
        [_bridge setStatus:@"Open a 2D viewer first."];
        return;
    }

    DCMPix *pix = [[viewer imageView] curDCM];
    if (!pix || pix.isRGB || !pix.fImage)
    {
        [_bridge setStatus:@"Threshold segmentation requires a grayscale CT/MR slice."];
        return;
    }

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
        [_bridge setStatus:@"No pixels matched the selected HU threshold range."];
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
    [_bridge setStatus:[NSString stringWithFormat:@"Created %@ brush ROI (%d×%d).", roiName, bw, bh]];
}

@end
