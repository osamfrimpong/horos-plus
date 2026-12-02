//
//  HorosQuickOpenAndExport.m
//  Horos
//
//  View Without Importing (zero-copy ephemeral preview) and Portable DICOM ZIP Export.
//

#import "HorosQuickOpenAndExport.h"
#import "BrowserController.h"
#import "ViewerController.h"
#import "DicomDatabase.h"
#import "DicomStudy.h"
#import "DicomSeries.h"
#import "DicomImage.h"
#import "DicomFile.h"
#import "DICOMExport.h"
#import "DCMObject.h"
#import <ImageIO/ImageIO.h>

static NSString * const kHorosPreviewPrefix = @"HorosQuickView-";
static NSMutableArray *gRetainedPreviewDatabases = nil;

static NSString *HorosSanitizePathComponent(NSString *raw, NSString *fallback)
{
    NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!trimmed.length)
        return fallback;
    NSCharacterSet *illegal = [NSCharacterSet characterSetWithCharactersInString:@"/\\:?%*|\"<>^"];
    NSArray *parts = [trimmed componentsSeparatedByCharactersInSet:illegal];
    NSString *joined = [[parts filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]] componentsJoinedByString:@"_"];
    if (joined.length > 64)
        joined = [joined substringToIndex:64];
    return joined.length ? joined : fallback;
}

static NSArray *HorosCollectCandidateFiles(NSArray *inputPaths, NSString *unzipRootDir)
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray *result = [NSMutableArray array];

    for (NSString *path in inputPaths)
    {
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:path isDirectory:&isDir])
            continue;

        if (isDir)
        {
            NSDirectoryEnumerator *en = [fm enumeratorAtPath:path];
            NSString *rel = nil;
            while ((rel = [en nextObject]) != nil)
            {
                if ([[rel lastPathComponent] hasPrefix:@"."])
                    continue;
                if ([rel rangeOfString:@"__MACOSX"].location != NSNotFound)
                    continue;
                NSString *full = [path stringByAppendingPathComponent:rel];
                BOOL subDir = NO;
                if ([fm fileExistsAtPath:full isDirectory:&subDir] && !subDir)
                    [result addObject:full];
            }
        }
        else if ([[[path pathExtension] lowercaseString] isEqualToString:@"zip"] ||
                 [[[path pathExtension] lowercaseString] isEqualToString:@"osirixzip"])
        {
            NSString *dest = [unzipRootDir stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
            [fm createDirectoryAtPath:dest withIntermediateDirectories:YES attributes:nil error:nil];
            NSTask *task = [[[NSTask alloc] init] autorelease];
            [task setLaunchPath:@"/usr/bin/ditto"];
            [task setArguments:@[@"-x", @"-k", path, dest]];
            @try {
                [task launch];
                [task waitUntilExit];
            } @catch (NSException *e) {
                NSLog(@"**** HorosQuickOpenAndExport unzip failed: %@", e);
            }
            NSArray *extracted = HorosCollectCandidateFiles(@[dest], unzipRootDir);
            [result addObjectsFromArray:extracted];
        }
        else
        {
            [result addObject:path];
        }
    }
    return result;
}

@implementation HorosQuickOpenAndExport

+ (void)cleanupStalePreviewSessions
{
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *tmp = NSTemporaryDirectory();
    NSArray *items = [fm contentsOfDirectoryAtPath:tmp error:nil];
    for (NSString *name in items)
    {
        if ([name hasPrefix:kHorosPreviewPrefix])
            [fm removeItemAtPath:[tmp stringByAppendingPathComponent:name] error:nil];
    }
}

+ (void)presentViewWithoutImportingPanelFromWindow:(NSWindow *)parentWindow
{
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    [panel setTitle:NSLocalizedString(@"View Without Importing", nil)];
    [panel setMessage:NSLocalizedString(@"Select DICOM files, folders, ZIP archives, or PNG/JPEG X-rays to view without adding to your Horos database.", nil)];
    [panel setPrompt:NSLocalizedString(@"View", nil)];
    [panel setAllowsMultipleSelection:YES];
    [panel setCanChooseFiles:YES];
    [panel setCanChooseDirectories:YES];

    void (^handler)(NSInteger) = ^(NSInteger result) {
        if (result != NSModalResponseOK)
            return;
        NSArray *paths = [panel.URLs valueForKeyPath:@"path"];
        [self openPathsWithoutImporting:paths];
    };

    if (parentWindow)
        [panel beginSheetModalForWindow:parentWindow completionHandler:handler];
    else
        [panel beginWithCompletionHandler:handler];
}

+ (void)openPathsWithoutImporting:(NSArray *)paths
{
    if (!paths.count)
        return;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *sessionDir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@%@", kHorosPreviewPrefix, [[NSUUID UUID] UUIDString]]];
    NSString *unzipDir = [sessionDir stringByAppendingPathComponent:@"Unzipped"];
    NSString *dbDir = [sessionDir stringByAppendingPathComponent:@"PreviewDB"];
    [fm createDirectoryAtPath:unzipDir withIntermediateDirectories:YES attributes:nil error:nil];
    [fm createDirectoryAtPath:dbDir withIntermediateDirectories:YES attributes:nil error:nil];

    NSArray *candidates = HorosCollectCandidateFiles(paths, unzipDir);
    if (!candidates.count)
    {
        NSAlert *alert = [[[NSAlert alloc] init] autorelease];
        [alert setAlertStyle:NSAlertStyleInformational];
        [alert setMessageText:NSLocalizedString(@"No Viewable Images Found", nil)];
        [alert setInformativeText:NSLocalizedString(@"No readable DICOM or X-ray image files were found in the selection.", nil)];
        [alert runModal];
        return;
    }

    DicomDatabase *previewDB = [DicomDatabase databaseAtPath:dbDir name:@"Quick View (Not Imported)"];
    if (!previewDB)
        return;

    if (!gRetainedPreviewDatabases)
        gRetainedPreviewDatabases = [[NSMutableArray alloc] init];
    [gRetainedPreviewDatabases addObject:previewDB];

    // Index DICOM and raster image files by reference into the ephemeral DB (no copy into user DB)
    NSArray *addedIDs = [previewDB addFilesAtPaths:candidates
                                 postNotifications:NO
                                         dicomOnly:NO
                               rereadExistingItems:NO
                                 generatedByOsiriX:NO
                                     importedFiles:NO
                                       returnArray:YES];

    NSArray *addedImages = [previewDB objectsWithIDs:addedIDs];
    if (!addedImages.count)
    {
        NSAlert *alert = [[[NSAlert alloc] init] autorelease];
        [alert setAlertStyle:NSAlertStyleWarning];
        [alert setMessageText:NSLocalizedString(@"Could Not Open Selection", nil)];
        [alert setInformativeText:NSLocalizedString(@"None of the selected files were readable DICOM or raster images.", nil)];
        [alert runModal];
        return;
    }

    // Group images by series
    NSMutableOrderedSet *seriesSet = [NSMutableOrderedSet orderedSet];
    for (DicomImage *img in addedImages)
    {
        if (img.series)
            [seriesSet addObject:img.series];
    }

    BrowserController *browser = [BrowserController currentBrowser];
    NSUInteger opened = 0;
    for (DicomSeries *series in seriesSet)
    {
        NSArray *sortedImages = [series sortedImages];
        if (!sortedImages.count)
            continue;
        [browser viewerDICOMInt:NO dcmFile:@[sortedImages] viewer:nil];
        opened++;
        if (opened >= 4)
            break;
    }
}

+ (void)exportPortableDICOMZipForBrowser:(BrowserController *)browser
{
    if (!browser)
        browser = [BrowserController currentBrowser];
    if (!browser)
        return;

    NSMutableArray *images = [NSMutableArray array];
    [browser filesForDatabaseOutlineSelection:images];
    if (!images.count)
        [browser filesForDatabaseMatrixSelection:images];

    if (!images.count)
    {
        NSAlert *alert = [[[NSAlert alloc] init] autorelease];
        [alert setAlertStyle:NSAlertStyleInformational];
        [alert setMessageText:NSLocalizedString(@"No Study or Series Selected", nil)];
        [alert setInformativeText:NSLocalizedString(@"Select a study or series in the database browser to export as a portable DICOM ZIP.", nil)];
        [alert runModal];
        return;
    }

    [self presentSavePanelAndExportImages:images fromWindow:[browser window]];
}

+ (void)exportPortableDICOMZipForViewer:(ViewerController *)viewer
{
    if (!viewer)
        return;

    NSArray *images = [viewer fileList];
    if (!images.count)
        return;

    [self presentSavePanelAndExportImages:images fromWindow:[viewer window]];
}

+ (void)presentSavePanelAndExportImages:(NSArray *)dicomImages fromWindow:(NSWindow *)parentWindow
{
    DicomImage *first = [dicomImages firstObject];
    NSString *patientName = HorosSanitizePathComponent(first.series.study.name, @"Study");
    NSString *studyDesc = HorosSanitizePathComponent(first.series.study.studyName, @"DICOM");
    NSString *defaultName = [NSString stringWithFormat:@"%@_%@.zip", patientName, studyDesc];

    NSSavePanel *savePanel = [NSSavePanel savePanel];
    [savePanel setTitle:NSLocalizedString(@"Export Portable DICOM ZIP", nil)];
    [savePanel setNameFieldStringValue:defaultName];
    [savePanel setAllowedFileTypes:@[@"zip"]];

    void (^handler)(NSInteger) = ^(NSInteger result) {
        if (result != NSModalResponseOK || !savePanel.URL)
            return;

        NSString *dstPath = savePanel.URL.path;
        NSError *error = nil;
        BOOL ok = [self writePortableDICOMZipFromImages:dicomImages toDestination:dstPath error:&error];
        if (ok)
        {
            [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[savePanel.URL]];
        }
        else
        {
            NSAlert *alert = [[[NSAlert alloc] init] autorelease];
            [alert setAlertStyle:NSAlertStyleWarning];
            [alert setMessageText:NSLocalizedString(@"Portable DICOM ZIP Export Failed", nil)];
            [alert setInformativeText:error.localizedDescription ?: NSLocalizedString(@"Could not create the ZIP archive.", nil)];
            [alert runModal];
        }
    };

    if (parentWindow)
        [savePanel beginSheetModalForWindow:parentWindow completionHandler:handler];
    else
        [savePanel beginWithCompletionHandler:handler];
}

+ (BOOL)writePortableDICOMZipFromImages:(NSArray *)dicomImages
                          toDestination:(NSString *)zipPath
                                  error:(NSError **)errorOut
{
    if (!dicomImages.count || !zipPath.length)
        return NO;

    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *stagingParent = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"HorosZipExport-%@", [[NSUUID UUID] UUIDString]]];
    NSString *rootName = [[zipPath lastPathComponent] stringByDeletingPathExtension];
    if (!rootName.length) rootName = @"Horos_DICOM_Export";
    NSString *stagingRoot = [stagingParent stringByAppendingPathComponent:rootName];

    NSError *err = nil;
    if (![fm createDirectoryAtPath:stagingRoot withIntermediateDirectories:YES attributes:nil error:&err])
    {
        if (errorOut) *errorOut = err;
        return NO;
    }

    NSMutableArray *manifestSeries = [NSMutableArray array];
    NSMutableDictionary *seriesCounters = [NSMutableDictionary dictionary];
    NSMutableSet *seenPaths = [NSMutableSet set];
    NSUInteger exportedCount = 0;

    for (DicomImage *img in dicomImages)
    {
        NSString *srcPath = img.completePath;
        if (!srcPath.length || [seenPaths containsObject:srcPath] || ![fm fileExistsAtPath:srcPath])
            continue;
        [seenPaths addObject:srcPath];

        NSString *patientDir = HorosSanitizePathComponent(img.series.study.name, @"Patient");
        NSString *studyDir = HorosSanitizePathComponent(img.series.study.studyName, @"Study");
        NSString *seriesUID = img.series.seriesDICOMUID ?: @"series";
        NSString *seriesLabel = [NSString stringWithFormat:@"S%@_%@",
                                 img.series.id ?: @(0),
                                 HorosSanitizePathComponent(img.series.name, img.series.modality ?: @"Series")];

        NSString *seriesPath = [[[stagingRoot stringByAppendingPathComponent:patientDir]
                                 stringByAppendingPathComponent:studyDir]
                                stringByAppendingPathComponent:seriesLabel];
        [fm createDirectoryAtPath:seriesPath withIntermediateDirectories:YES attributes:nil error:nil];

        NSUInteger idx = [[seriesCounters objectForKey:seriesUID] unsignedIntegerValue] + 1;
        [seriesCounters setObject:@(idx) forKey:seriesUID];

        NSString *ext = [[srcPath pathExtension] lowercaseString];
        if (!ext.length) ext = @"dcm";
        NSString *dstFile = [seriesPath stringByAppendingPathComponent:[NSString stringWithFormat:@"IMG%05lu.%@", (unsigned long)idx, ext]];

        if ([fm copyItemAtPath:srcPath toPath:dstFile error:nil])
        {
            exportedCount++;
            if (idx == 1)
            {
                [manifestSeries addObject:@{
                    @"patientName": img.series.study.name ?: @"",
                    @"patientID": img.series.study.patientID ?: @"",
                    @"studyInstanceUID": img.series.study.studyInstanceUID ?: @"",
                    @"studyDescription": img.series.study.studyName ?: @"",
                    @"seriesInstanceUID": seriesUID,
                    @"seriesDescription": img.series.name ?: @"",
                    @"modality": img.series.modality ?: @"",
                    @"folder": [NSString stringWithFormat:@"%@/%@/%@", patientDir, studyDir, seriesLabel],
                }];
            }
        }
    }

    if (exportedCount == 0)
    {
        [fm removeItemAtPath:stagingParent error:nil];
        if (errorOut)
        {
            *errorOut = [NSError errorWithDomain:@"HorosZipExport"
                                            code:1
                                        userInfo:@{NSLocalizedDescriptionKey: @"No readable DICOM files were available to export."}];
        }
        return NO;
    }

    // Write portable manifest.json
    NSISO8601DateFormatter *iso = [[[NSISO8601DateFormatter alloc] init] autorelease];
    NSDictionary *manifest = @{
        @"format": @"horos.portable-dicom-zip.v1",
        @"exportedAt": [iso stringFromDate:[NSDate date]] ?: @"",
        @"instanceCount": @(exportedCount),
        @"series": manifestSeries,
    };
    NSData *manifestData = [NSJSONSerialization dataWithJSONObject:manifest options:NSJSONWritingPrettyPrinted error:nil];
    if (manifestData)
        [manifestData writeToFile:[stagingRoot stringByAppendingPathComponent:@"manifest.json"] atomically:YES];

    [fm removeItemAtPath:zipPath error:nil];

    NSTask *zipTask = [[[NSTask alloc] init] autorelease];
    [zipTask setLaunchPath:@"/usr/bin/ditto"];
    [zipTask setArguments:@[@"-c", @"-k", @"--sequesterRsrc", @"--keepParent", stagingRoot, zipPath]];
    @try {
        [zipTask launch];
        [zipTask waitUntilExit];
    } @catch (NSException *e) {
        [fm removeItemAtPath:stagingParent error:nil];
        if (errorOut)
            *errorOut = [NSError errorWithDomain:@"HorosZipExport" code:2 userInfo:@{NSLocalizedDescriptionKey: e.reason ?: @"ZIP task failed."}];
        return NO;
    }

    BOOL ok = ([zipTask terminationStatus] == 0 && [fm fileExistsAtPath:zipPath]);
    [fm removeItemAtPath:stagingParent error:nil];

    if (!ok && errorOut)
        *errorOut = [NSError errorWithDomain:@"HorosZipExport" code:3 userInfo:@{NSLocalizedDescriptionKey: @"Archiving with ditto failed."}];

    return ok;
}

@end
