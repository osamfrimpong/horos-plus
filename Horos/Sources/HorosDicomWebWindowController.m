//
//  HorosDicomWebWindowController.m
//  Horos
//
//  DICOMweb QIDO-RS / WADO-RS / STOW-RS browser window.
//

#import "HorosDicomWebWindowController.h"
#import "HorosDicomWebClient.h"
#import "BrowserController.h"
#import "DicomDatabase.h"
#import "DicomImage.h"
#import "HorosUITheme.h"

@interface HorosDicomWebWindowController ()
{
    HorosDicomWebClient *_client;
    NSMutableArray *_studies;
    NSMutableArray *_seriesList;

    NSTextField *_urlField;
    NSTextField *_userField;
    NSSecureTextField *_passField;
    NSTextField *_searchNameField;
    NSTextField *_searchIDField;
    NSPopUpButton *_modalityPopup;
    NSTableView *_studiesTable;
    NSTableView *_seriesTable;
    NSTextField *_statusLabel;
    NSButton *_retrieveButton;
    NSButton *_uploadButton;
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
    NSWindow *win = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 820, 560)
                                                 styleMask:(NSWindowStyleMaskTitled |
                                                            NSWindowStyleMaskClosable |
                                                            NSWindowStyleMaskResizable |
                                                            NSWindowStyleMaskMiniaturizable)
                                                   backing:NSBackingStoreBuffered
                                                     defer:NO] autorelease];
    [win setTitle:NSLocalizedString(@"DICOMweb Server (QIDO-RS / WADO-RS / STOW-RS)", nil)];
    [win setMinSize:NSMakeSize(680, 440)];
    [win center];

    self = [super initWithWindow:win];
    if (self)
    {
        _client = [[HorosDicomWebClient clientFromUserDefaults] retain];
        _studies = [[NSMutableArray alloc] init];
        _seriesList = [[NSMutableArray alloc] init];
        [self buildUI];
        [HorosUITheme applyToWindow:win];
    }
    return self;
}

- (void)dealloc
{
    [_client release];
    [_studies release];
    [_seriesList release];
    [super dealloc];
}

- (NSTextField *)makeLabel:(NSString *)text frame:(NSRect)frame
{
    NSTextField *lbl = [[[NSTextField alloc] initWithFrame:frame] autorelease];
    [lbl setStringValue:text];
    [lbl setEditable:NO];
    [lbl setSelectable:NO];
    [lbl setBezeled:NO];
    [lbl setDrawsBackground:NO];
    [lbl setFont:[NSFont systemFontOfSize:11]];
    return lbl;
}

- (void)buildUI
{
    NSView *root = [[self window] contentView];
    CGFloat W = NSWidth(root.bounds);
    CGFloat H = NSHeight(root.bounds);

    // Row 1: Server connection settings
    NSTextField *urlLbl = [self makeLabel:@"DICOMweb URL:" frame:NSMakeRect(12, H - 32, 92, 18)];
    [urlLbl setAutoresizingMask:NSViewMaxXMargin | NSViewMinYMargin];
    [root addSubview:urlLbl];

    _urlField = [[[NSTextField alloc] initWithFrame:NSMakeRect(108, H - 34, 290, 22)] autorelease];
    [_urlField setStringValue:_client.baseURL ?: @""];
    [_urlField setPlaceholderString:@"http://127.0.0.1:8042/dicom-web"];
    [_urlField setFont:[NSFont systemFontOfSize:11]];
    [_urlField setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
    [root addSubview:_urlField];

    NSTextField *uLbl = [self makeLabel:@"User:" frame:NSMakeRect(408, H - 32, 36, 18)];
    [uLbl setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    [root addSubview:uLbl];

    _userField = [[[NSTextField alloc] initWithFrame:NSMakeRect(446, H - 34, 96, 22)] autorelease];
    [_userField setStringValue:_client.username ?: @""];
    [_userField setFont:[NSFont systemFontOfSize:11]];
    [_userField setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    [root addSubview:_userField];

    NSTextField *pLbl = [self makeLabel:@"Pass:" frame:NSMakeRect(548, H - 32, 36, 18)];
    [pLbl setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    [root addSubview:pLbl];

    _passField = [[[NSSecureTextField alloc] initWithFrame:NSMakeRect(586, H - 34, 96, 22)] autorelease];
    [_passField setStringValue:_client.password ?: @""];
    [_passField setFont:[NSFont systemFontOfSize:11]];
    [_passField setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    [root addSubview:_passField];

    NSButton *testBtn = [[[NSButton alloc] initWithFrame:NSMakeRect(W - 126, H - 36, 56, 26)] autorelease];
    [testBtn setBezelStyle:NSBezelStyleRounded];
    [testBtn setTitle:@"Test"];
    [testBtn setTarget:self];
    [testBtn setAction:@selector(testConnection:)];
    [testBtn setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    [root addSubview:testBtn];

    NSButton *queryBtn = [[[NSButton alloc] initWithFrame:NSMakeRect(W - 68, H - 36, 58, 26)] autorelease];
    [queryBtn setBezelStyle:NSBezelStyleRounded];
    [queryBtn setTitle:@"Query"];
    [queryBtn setTarget:self];
    [queryBtn setAction:@selector(searchStudies:)];
    [queryBtn setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
    [root addSubview:queryBtn];

    // Row 2: QIDO-RS Filters
    NSTextField *nLbl = [self makeLabel:@"Patient Name:" frame:NSMakeRect(12, H - 64, 82, 18)];
    [nLbl setAutoresizingMask:NSViewMaxXMargin | NSViewMinYMargin];
    [root addSubview:nLbl];

    _searchNameField = [[[NSTextField alloc] initWithFrame:NSMakeRect(98, H - 66, 170, 22)] autorelease];
    [_searchNameField setPlaceholderString:@"Any"];
    [_searchNameField setFont:[NSFont systemFontOfSize:11]];
    [_searchNameField setTarget:self];
    [_searchNameField setAction:@selector(searchStudies:)];
    [_searchNameField setAutoresizingMask:NSViewMaxXMargin | NSViewMinYMargin];
    [root addSubview:_searchNameField];

    NSTextField *idLbl = [self makeLabel:@"Patient ID:" frame:NSMakeRect(278, H - 64, 66, 18)];
    [idLbl setAutoresizingMask:NSViewMaxXMargin | NSViewMinYMargin];
    [root addSubview:idLbl];

    _searchIDField = [[[NSTextField alloc] initWithFrame:NSMakeRect(346, H - 66, 140, 22)] autorelease];
    [_searchIDField setPlaceholderString:@"Any"];
    [_searchIDField setFont:[NSFont systemFontOfSize:11]];
    [_searchIDField setTarget:self];
    [_searchIDField setAction:@selector(searchStudies:)];
    [_searchIDField setAutoresizingMask:NSViewMaxXMargin | NSViewMinYMargin];
    [root addSubview:_searchIDField];

    NSTextField *mLbl = [self makeLabel:@"Modality:" frame:NSMakeRect(496, H - 64, 56, 18)];
    [mLbl setAutoresizingMask:NSViewMaxXMargin | NSViewMinYMargin];
    [root addSubview:mLbl];

    _modalityPopup = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(554, H - 68, 96, 24) pullsDown:NO] autorelease];
    [_modalityPopup addItemsWithTitles:@[@"All", @"CT", @"MR", @"DX", @"CR", @"US", @"PT", @"MG"]];
    [_modalityPopup setAutoresizingMask:NSViewMaxXMargin | NSViewMinYMargin];
    [root addSubview:_modalityPopup];

    // Studies Table (top half)
    CGFloat midY = 230.0;
    NSScrollView *studyScroll = [[[NSScrollView alloc] initWithFrame:NSMakeRect(12, midY, W - 24, H - midY - 76)] autorelease];
    [studyScroll setHasVerticalScroller:YES];
    [studyScroll setBorderType:NSBezelBorder];
    [studyScroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];

    _studiesTable = [[[NSTableView alloc] initWithFrame:studyScroll.bounds] autorelease];
    [_studiesTable setUsesAlternatingRowBackgroundColors:YES];
    [_studiesTable setDataSource:self];
    [_studiesTable setDelegate:self];

    NSArray *studyCols = @[
        @[@"patientName", @"Patient Name", @180],
        @[@"patientID",   @"Patient ID",   @110],
        @[@"studyDate",   @"Date",         @84],
        @[@"modalities",  @"Modality",     @72],
        @[@"description", @"Study Description", @240],
        @[@"counts",      @"Series/Imgs",  @84],
    ];
    for (NSArray *spec in studyCols)
    {
        NSTableColumn *col = [[[NSTableColumn alloc] initWithIdentifier:spec[0]] autorelease];
        [col setTitle:spec[1]];
        [col setWidth:[spec[2] doubleValue]];
        [_studiesTable addTableColumn:col];
    }
    [studyScroll setDocumentView:_studiesTable];
    [root addSubview:studyScroll];

    // Series Table (bottom half)
    NSScrollView *seriesScroll = [[[NSScrollView alloc] initWithFrame:NSMakeRect(12, 48, W - 24, midY - 58)] autorelease];
    [seriesScroll setHasVerticalScroller:YES];
    [seriesScroll setBorderType:NSBezelBorder];
    [seriesScroll setAutoresizingMask:NSViewWidthSizable | NSViewMaxYMargin];

    _seriesTable = [[[NSTableView alloc] initWithFrame:seriesScroll.bounds] autorelease];
    [_seriesTable setUsesAlternatingRowBackgroundColors:YES];
    [_seriesTable setDataSource:self];
    [_seriesTable setDelegate:self];

    NSArray *seriesCols = @[
        @[@"seriesNumber", @"#",            @46],
        @[@"modality",     @"Modality",     @72],
        @[@"description",  @"Series Description", @380],
        @[@"instances",    @"Instances",    @84],
        @[@"uid",          @"Series UID",   @190],
    ];
    for (NSArray *spec in seriesCols)
    {
        NSTableColumn *col = [[[NSTableColumn alloc] initWithIdentifier:spec[0]] autorelease];
        [col setTitle:spec[1]];
        [col setWidth:[spec[2] doubleValue]];
        [_seriesTable addTableColumn:col];
    }
    [seriesScroll setDocumentView:_seriesTable];
    [root addSubview:seriesScroll];

    // Bottom status + actions
    _statusLabel = [self makeLabel:@"Configure a DICOMweb endpoint (e.g. Orthanc) and click Query." frame:NSMakeRect(12, 14, W - 360, 18)];
    [_statusLabel setTextColor:[NSColor secondaryLabelColor]];
    [_statusLabel setAutoresizingMask:NSViewWidthSizable | NSViewMaxYMargin];
    [root addSubview:_statusLabel];

    _uploadButton = [[[NSButton alloc] initWithFrame:NSMakeRect(W - 336, 10, 162, 26)] autorelease];
    [_uploadButton setBezelStyle:NSBezelStyleRounded];
    [_uploadButton setTitle:@"Send Local (STOW-RS)"];
    [_uploadButton setTarget:self];
    [_uploadButton setAction:@selector(uploadSelectedLocalStudy:)];
    [_uploadButton setAutoresizingMask:NSViewMinXMargin | NSViewMaxYMargin];
    [root addSubview:_uploadButton];

    _retrieveButton = [[[NSButton alloc] initWithFrame:NSMakeRect(W - 168, 10, 156, 26)] autorelease];
    [_retrieveButton setBezelStyle:NSBezelStyleRounded];
    [_retrieveButton setTitle:@"Retrieve (WADO-RS)"];
    [_retrieveButton setTarget:self];
    [_retrieveButton setAction:@selector(retrieveSelectedSeries:)];
    [_retrieveButton setEnabled:NO];
    [_retrieveButton setAutoresizingMask:NSViewMinXMargin | NSViewMaxYMargin];
    [root addSubview:_retrieveButton];
}

- (void)syncClientFromFields
{
    _client.baseURL = [_urlField stringValue];
    _client.username = [_userField stringValue];
    _client.password = [_passField stringValue];
    [_client saveToUserDefaults];
}

- (void)showDicomWebBrowser:(id)sender
{
    [self showWindow:sender];
    [[self window] makeKeyAndOrderFront:sender];
}

- (IBAction)testConnection:(id)sender
{
    [self syncClientFromFields];
    [_statusLabel setStringValue:@"Testing DICOMweb connection..."];
    [_client testConnectionWithCompletion:^(BOOL ok, NSString *message) {
        [_statusLabel setStringValue:message ?: (ok ? @"Connected" : @"Failed")];
    }];
}

- (IBAction)searchStudies:(id)sender
{
    [self syncClientFromFields];
    [_statusLabel setStringValue:@"Querying studies (QIDO-RS)..."];
    [_studies removeAllObjects];
    [_seriesList removeAllObjects];
    [_studiesTable reloadData];
    [_seriesTable reloadData];
    [_retrieveButton setEnabled:NO];

    [_client searchStudiesWithPatientName:[_searchNameField stringValue]
                                patientID:[_searchIDField stringValue]
                                 modality:[_modalityPopup titleOfSelectedItem]
                               completion:^(NSArray *studies, NSError *error) {
        if (error)
        {
            [_statusLabel setStringValue:error.localizedDescription ?: @"Query failed."];
            return;
        }
        [_studies setArray:studies ?: @[]];
        [_studiesTable reloadData];
        [_statusLabel setStringValue:[NSString stringWithFormat:@"Found %lu study(ies).", (unsigned long)_studies.count]];
    }];
}

- (IBAction)retrieveSelectedSeries:(id)sender
{
    NSInteger sRow = [_seriesTable selectedRow];
    if (sRow < 0 || sRow >= (NSInteger)_seriesList.count)
    {
        if (_seriesList.count > 0)
            sRow = 0;
        else
            return;
    }

    HorosDicomWebSeries *ser = [_seriesList objectAtIndex:sRow];
    [self syncClientFromFields];
    [_statusLabel setStringValue:[NSString stringWithFormat:@"Retrieving series %@ via WADO-RS...", ser.seriesDescription.length ? ser.seriesDescription : ser.modality]];
    [_retrieveButton setEnabled:NO];

    NSString *tmpDir = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"HorosWADO-%@", [[NSUUID UUID] UUIDString]]];
    [_client retrieveSeriesForStudyUID:ser.studyInstanceUID
                             seriesUID:ser.seriesInstanceUID
                           toDirectory:tmpDir
                            completion:^(NSArray *downloadedPaths, NSError *error) {
        [_retrieveButton setEnabled:YES];
        if (error || !downloadedPaths.count)
        {
            [_statusLabel setStringValue:error.localizedDescription ?: @"Retrieve failed."];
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
            [_statusLabel setStringValue:[NSString stringWithFormat:@"Imported %lu DICOM instance(s) into Horos database.", (unsigned long)importedPaths.count]];
        }
    }];
}

- (IBAction)uploadSelectedLocalStudy:(id)sender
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
        [_statusLabel setStringValue:@"Select a local study or series in the Horos browser first."];
        return;
    }

    [self syncClientFromFields];
    [_statusLabel setStringValue:[NSString stringWithFormat:@"Uploading %lu DICOM file(s) via STOW-RS...", (unsigned long)paths.count]];
    [_uploadButton setEnabled:NO];

    [_client storeDICOMFilesAtPaths:paths completion:^(BOOL success, NSString *summary, NSError *error) {
        [_uploadButton setEnabled:YES];
        [_statusLabel setStringValue:summary ?: (success ? @"Uploaded." : @"Upload failed.")];
    }];
}

#pragma mark - NSTableViewDataSource / Delegate

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
    return (tableView == _studiesTable) ? (NSInteger)_studies.count : (NSInteger)_seriesList.count;
}

- (id)tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
    NSString *ident = [tableColumn identifier];
    if (tableView == _studiesTable)
    {
        HorosDicomWebStudy *s = [_studies objectAtIndex:row];
        if ([ident isEqualToString:@"patientName"]) return s.patientName ?: @"";
        if ([ident isEqualToString:@"patientID"])   return s.patientID ?: @"";
        if ([ident isEqualToString:@"studyDate"])   return s.studyDate ?: @"";
        if ([ident isEqualToString:@"modalities"])  return [s.modalities componentsJoinedByString:@", "] ?: @"";
        if ([ident isEqualToString:@"description"]) return s.studyDescription ?: @"";
        if ([ident isEqualToString:@"counts"])      return [NSString stringWithFormat:@"%ld / %ld", (long)s.seriesCount, (long)s.instanceCount];
        return @"";
    }
    else
    {
        HorosDicomWebSeries *ser = [_seriesList objectAtIndex:row];
        if ([ident isEqualToString:@"seriesNumber"]) return [NSString stringWithFormat:@"%ld", (long)ser.seriesNumber];
        if ([ident isEqualToString:@"modality"])     return ser.modality ?: @"";
        if ([ident isEqualToString:@"description"])  return ser.seriesDescription ?: @"";
        if ([ident isEqualToString:@"instances"])    return [NSString stringWithFormat:@"%ld", (long)ser.instanceCount];
        if ([ident isEqualToString:@"uid"])          return ser.seriesInstanceUID ?: @"";
        return @"";
    }
}

- (void)tableViewSelectionDidChange:(NSNotification *)notification
{
    if ([notification object] == _studiesTable)
    {
        NSInteger row = [_studiesTable selectedRow];
        [_seriesList removeAllObjects];
        [_seriesTable reloadData];
        [_retrieveButton setEnabled:NO];
        if (row < 0 || row >= (NSInteger)_studies.count)
            return;

        HorosDicomWebStudy *study = [_studies objectAtIndex:row];
        [_statusLabel setStringValue:@"Loading series list..."];
        [_client searchSeriesForStudyUID:study.studyInstanceUID completion:^(NSArray *seriesList, NSError *error) {
            if (error)
            {
                [_statusLabel setStringValue:error.localizedDescription ?: @"Could not load series."];
                return;
            }
            [_seriesList setArray:seriesList ?: @[]];
            [_seriesTable reloadData];
            [_retrieveButton setEnabled:(_seriesList.count > 0)];
            [_statusLabel setStringValue:[NSString stringWithFormat:@"Loaded %lu series.", (unsigned long)_seriesList.count]];
        }];
    }
    else if ([notification object] == _seriesTable)
    {
        [_retrieveButton setEnabled:([_seriesTable selectedRow] >= 0)];
    }
}

@end
