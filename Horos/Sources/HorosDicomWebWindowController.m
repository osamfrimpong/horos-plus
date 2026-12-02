//
//  HorosDicomWebWindowController.m
//  Horos
//
//  DICOMweb QIDO-RS / WADO-RS / STOW-RS browser window.
//  Presented via native macOS SwiftUI (HorosDicomWebBrowserBridge).
//

#import "HorosDicomWebWindowController.h"
#import "HorosDicomWebClient.h"
#import "BrowserController.h"
#import "DicomDatabase.h"
#import "DicomImage.h"
#import "Horos-Swift.h"

@interface HorosDicomWebWindowController ()
{
    HorosDicomWebClient *_client;
    NSMutableArray *_studies;
    NSMutableArray *_seriesList;
    HorosDicomWebBrowserBridge *_bridge;
}
@end

@implementation HorosDicomWebWindowController

static HorosDicomWebWindowController *gSharedDicomWebController = nil;

+ (HorosDicomWebWindowController *)sharedController
{
    if (!gSharedDicomWebController)
        gSharedDicomWebController = [[HorosDicomWebWindowController alloc] init];
    return gSharedDicomWebController;
}

- (id)init
{
    NSWindow *win = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 880, 600)
                                                 styleMask:(NSWindowStyleMaskTitled |
                                                            NSWindowStyleMaskClosable |
                                                            NSWindowStyleMaskResizable |
                                                            NSWindowStyleMaskMiniaturizable)
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    [win setTitle:NSLocalizedString(@"DICOMweb Server (QIDO-RS / WADO-RS / STOW-RS)", nil)];
    [win setMinSize:NSMakeSize(720, 480)];
    [win center];

    self = [super initWithWindow:win];
    if (self)
    {
        _client = [[HorosDicomWebClient clientFromUserDefaults] retain];
        _studies = [[NSMutableArray alloc] init];
        _seriesList = [[NSMutableArray alloc] init];

        _bridge = [[HorosDicomWebBrowserBridge alloc] initWithBaseURL:(_client.baseURL ?: @"")
                                                             username:(_client.username ?: @"")
                                                             password:(_client.password ?: @"")];

        __weak HorosDicomWebWindowController *weakSelf = self;
        _bridge.onTestConnection = ^(NSString *url, NSString *user, NSString *pass) {
            [weakSelf testConnectionWithURL:url username:user password:pass];
        };
        _bridge.onQueryStudies = ^(NSString *url, NSString *user, NSString *pass, NSString *name, NSString *pid, NSString *modality) {
            [weakSelf searchStudiesWithURL:url username:user password:pass patientName:name patientID:pid modality:modality];
        };
        _bridge.onSelectStudy = ^(NSInteger idx) {
            [weakSelf selectStudyAtIndex:idx];
        };
        _bridge.onRetrieveSeries = ^(NSInteger idx, NSString *url, NSString *user, NSString *pass) {
            [weakSelf retrieveSeriesAtIndex:idx url:url username:user password:pass];
        };
        _bridge.onUploadLocalStudy = ^(NSString *url, NSString *user, NSString *pass) {
            [weakSelf uploadSelectedLocalStudyWithURL:url username:user password:pass];
        };

        NSView *hostedView = _bridge.view;
        hostedView.frame = win.contentView.bounds;
        hostedView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [win setContentView:hostedView];
    }
    return self;
}

- (void)dealloc
{
    _bridge.onTestConnection = nil;
    _bridge.onQueryStudies = nil;
    _bridge.onSelectStudy = nil;
    _bridge.onRetrieveSeries = nil;
    _bridge.onUploadLocalStudy = nil;
    [_bridge release];
    [_client release];
    [_studies release];
    [_seriesList release];
    [super dealloc];
}

- (void)syncClientWithURL:(NSString *)url username:(NSString *)user password:(NSString *)pass
{
    _client.baseURL = url ?: @"";
    _client.username = user ?: @"";
    _client.password = pass ?: @"";
    [_client saveToUserDefaults];
}

- (void)showDicomWebBrowser:(id)sender
{
    [self showWindow:sender];
    [[self window] makeKeyAndOrderFront:sender];
}

- (void)testConnectionWithURL:(NSString *)url username:(NSString *)user password:(NSString *)pass
{
    [self syncClientWithURL:url username:user password:pass];
    [_bridge setStatus:@"Testing DICOMweb connection..." busy:YES];
    [_client testConnectionWithCompletion:^(BOOL ok, NSString *message) {
        [_bridge setStatus:(message ?: (ok ? @"Connected" : @"Failed")) busy:NO];
    }];
}

- (void)searchStudiesWithURL:(NSString *)url
                    username:(NSString *)user
                    password:(NSString *)pass
                 patientName:(NSString *)name
                   patientID:(NSString *)pid
                    modality:(NSString *)modality
{
    [self syncClientWithURL:url username:user password:pass];
    [_bridge setStatus:@"Querying studies (QIDO-RS)..." busy:YES];
    [_studies removeAllObjects];
    [_seriesList removeAllObjects];
    [_bridge setStudies:@[]];
    [_bridge setSeries:@[]];

    [_client searchStudiesWithPatientName:(name ?: @"")
                                patientID:(pid ?: @"")
                                 modality:(modality ?: @"All")
                               completion:^(NSArray *studies, NSError *error) {
        if (error)
        {
            [_bridge setStatus:(error.localizedDescription ?: @"Query failed.") busy:NO];
            return;
        }
        [_studies setArray:studies ?: @[]];
        NSMutableArray<HorosDicomWebStudyDTO *> *dtos = [NSMutableArray arrayWithCapacity:_studies.count];
        for (NSUInteger i = 0; i < _studies.count; i++)
        {
            HorosDicomWebStudy *s = [_studies objectAtIndex:i];
            HorosDicomWebStudyDTO *dto = [[[HorosDicomWebStudyDTO alloc] initWithRowIndex:(NSInteger)i
                                                                              patientName:(s.patientName ?: @"")
                                                                                patientID:(s.patientID ?: @"")
                                                                                studyDate:(s.studyDate ?: @"")
                                                                               modalities:([s.modalities componentsJoinedByString:@", "] ?: @"")
                                                                         studyDescription:(s.studyDescription ?: @"")
                                                                              seriesCount:s.seriesCount
                                                                            instanceCount:s.instanceCount] autorelease];
            [dtos addObject:dto];
        }
        [_bridge setStudies:dtos];
        [_bridge setStatus:[NSString stringWithFormat:@"Found %lu study(ies).", (unsigned long)_studies.count] busy:NO];
    }];
}

- (void)selectStudyAtIndex:(NSInteger)row
{
    [_seriesList removeAllObjects];
    [_bridge setSeries:@[]];
    if (row < 0 || row >= (NSInteger)_studies.count)
        return;

    HorosDicomWebStudy *study = [_studies objectAtIndex:row];
    [_bridge setStatus:@"Loading series list..." busy:YES];
    [_client searchSeriesForStudyUID:study.studyInstanceUID completion:^(NSArray *seriesList, NSError *error) {
        if (error)
        {
            [_bridge setStatus:(error.localizedDescription ?: @"Could not load series.") busy:NO];
            return;
        }
        [_seriesList setArray:seriesList ?: @[]];
        NSMutableArray<HorosDicomWebSeriesDTO *> *dtos = [NSMutableArray arrayWithCapacity:_seriesList.count];
        for (NSUInteger i = 0; i < _seriesList.count; i++)
        {
            HorosDicomWebSeries *ser = [_seriesList objectAtIndex:i];
            HorosDicomWebSeriesDTO *dto = [[[HorosDicomWebSeriesDTO alloc] initWithRowIndex:(NSInteger)i
                                                                               seriesNumber:ser.seriesNumber
                                                                                   modality:(ser.modality ?: @"")
                                                                          seriesDescription:(ser.seriesDescription ?: @"")
                                                                              instanceCount:ser.instanceCount
                                                                          seriesInstanceUID:(ser.seriesInstanceUID ?: @"")] autorelease];
            [dtos addObject:dto];
        }
        [_bridge setSeries:dtos];
        [_bridge setStatus:[NSString stringWithFormat:@"Loaded %lu series.", (unsigned long)_seriesList.count] busy:NO];
    }];
}

- (void)retrieveSeriesAtIndex:(NSInteger)sRow url:(NSString *)url username:(NSString *)user password:(NSString *)pass
{
    if (sRow < 0 || sRow >= (NSInteger)_seriesList.count)
    {
        if (_seriesList.count > 0)
            sRow = 0;
        else
            return;
    }

    HorosDicomWebSeries *ser = [_seriesList objectAtIndex:sRow];
    [self syncClientWithURL:url username:user password:pass];
    [_bridge setRetrieving:YES];
    [_bridge setStatus:[NSString stringWithFormat:@"Retrieving series %@ via WADO-RS...",
                        ser.seriesDescription.length ? ser.seriesDescription : ser.modality]
                  busy:YES];

    NSString *tmpDir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"HorosWADO-%@", [[NSUUID UUID] UUIDString]]];
    [_client retrieveSeriesForStudyUID:ser.studyInstanceUID
                             seriesUID:ser.seriesInstanceUID
                           toDirectory:tmpDir
                            completion:^(NSArray *downloadedPaths, NSError *error) {
        [_bridge setRetrieving:NO];
        if (error || !downloadedPaths.count)
        {
            [_bridge setStatus:(error.localizedDescription ?: @"Retrieve failed.") busy:NO];
            return;
        }

        BrowserController *browser = [BrowserController currentBrowser];
        DicomDatabase *db = [browser database];
        NSMutableArray *importedPaths = [NSMutableArray array];
        for (NSString *src in downloadedPaths)
        {
            NSString *dst = [db uniquePathForNewDataFileWithExtension:@"dcm"];
            if ([[NSFileManager defaultManager] copyItemAtPath:src toPath:dst error:nil])
                [importedPaths addObject:dst];
        }
        [[NSFileManager defaultManager] removeItemAtPath:tmpDir error:nil];

        if (importedPaths.count)
        {
            [db addFilesAtPaths:importedPaths
              postNotifications:YES
                      dicomOnly:YES
            rereadExistingItems:YES
              generatedByOsiriX:NO
                  importedFiles:YES
                    returnArray:NO];
            [_bridge setStatus:[NSString stringWithFormat:@"Imported %lu DICOM instance(s) into Horos database.", (unsigned long)importedPaths.count]
                          busy:NO];
        }
    }];
}

- (void)uploadSelectedLocalStudyWithURL:(NSString *)url username:(NSString *)user password:(NSString *)pass
{
    BrowserController *browser = [BrowserController currentBrowser];
    NSMutableArray *images = [NSMutableArray array];
    [browser filesForDatabaseOutlineSelection:images];
    if (!images.count)
        [browser filesForDatabaseMatrixSelection:images];

    NSMutableArray *paths = [NSMutableArray array];
    for (DicomImage *img in images)
    {
        if (img.completePath.length && [[NSFileManager defaultManager] fileExistsAtPath:img.completePath])
            [paths addObject:img.completePath];
    }

    if (!paths.count)
    {
        [_bridge setStatus:@"Select a local study or series in the Horos browser first." busy:NO];
        return;
    }

    [self syncClientWithURL:url username:user password:pass];
    [_bridge setUploading:YES];
    [_bridge setStatus:[NSString stringWithFormat:@"Uploading %lu DICOM file(s) via STOW-RS...", (unsigned long)paths.count] busy:YES];

    [_client storeDICOMFilesAtPaths:paths completion:^(BOOL success, NSString *summary, NSError *error) {
        [_bridge setUploading:NO];
        [_bridge setStatus:(summary ?: (success ? @"Uploaded." : @"Upload failed.")) busy:NO];
    }];
}

#pragma mark - Legacy NSTableViewDataSource Compatibility

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return (NSInteger)_studies.count;
}

@end
