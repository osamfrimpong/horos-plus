//
//  HorosDicomWebClient.m
//  Horos
//
//  Native DICOMweb client (QIDO-RS, WADO-RS, STOW-RS).
//

#import "HorosDicomWebClient.h"

static NSString * const kDicomWebBaseURLKey = @"HorosDicomWebBaseURL";
static NSString * const kDicomWebUsernameKey = @"HorosDicomWebUsername";
static NSString * const kDicomWebPasswordKey = @"HorosDicomWebPassword";
static NSString * const kDicomWebTokenKey = @"HorosDicomWebBearerToken";

@implementation HorosDicomWebStudy
- (void)dealloc
{
    [_patientName release];
    [_patientID release];
    [_studyInstanceUID release];
    [_studyDate release];
    [_studyDescription release];
    [_accessionNumber release];
    [_modalities release];
    [super dealloc];
}
@end

@implementation HorosDicomWebSeries
- (void)dealloc
{
    [_studyInstanceUID release];
    [_seriesInstanceUID release];
    [_seriesDescription release];
    [_modality release];
    [super dealloc];
}
@end

static NSString *HorosDicomJSONString(NSDictionary *item, NSString *tag, NSString *fallback)
{
    NSDictionary *entry = [item objectForKey:tag];
    if (![entry isKindOfClass:[NSDictionary class]])
        return fallback;
    NSArray *vals = [entry objectForKey:@"Value"];
    if (![vals isKindOfClass:[NSArray class]] || !vals.count)
        return fallback;
    id first = [vals objectAtIndex:0];
    if ([first isKindOfClass:[NSString class]])
        return (NSString *)first;
    if ([first isKindOfClass:[NSNumber class]])
        return [(NSNumber *)first stringValue];
    if ([first isKindOfClass:[NSDictionary class]])
    {
        NSString *alpha = [(NSDictionary *)first objectForKey:@"Alphabetic"];
        if ([alpha isKindOfClass:[NSString class]] && alpha.length)
            return alpha;
    }
    return fallback;
}

static NSArray *HorosDicomJSONStrings(NSDictionary *item, NSString *tag)
{
    NSDictionary *entry = [item objectForKey:tag];
    if (![entry isKindOfClass:[NSDictionary class]])
        return @[];
    NSArray *vals = [entry objectForKey:@"Value"];
    if (![vals isKindOfClass:[NSArray class]])
        return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (id v in vals)
    {
        if ([v isKindOfClass:[NSString class]])
            [out addObject:v];
        else if ([v isKindOfClass:[NSNumber class]])
            [out addObject:[(NSNumber *)v stringValue]];
    }
    return out;
}

static NSInteger HorosDicomJSONInteger(NSDictionary *item, NSString *tag, NSInteger fallback)
{
    NSString *s = HorosDicomJSONString(item, tag, nil);
    return s.length ? [s integerValue] : fallback;
}

static NSString *HorosExtractBoundary(NSString *contentType)
{
    if (!contentType.length)
        return nil;
    NSRange r = [contentType rangeOfString:@"boundary=" options:NSCaseInsensitiveSearch];
    if (r.location == NSNotFound)
        return nil;
    NSString *rest = [contentType substringFromIndex:NSMaxRange(r)];
    NSCharacterSet *seps = [NSCharacterSet characterSetWithCharactersInString:@"; \t\r\n"];
    if ([rest hasPrefix:@"\""])
    {
        rest = [rest substringFromIndex:1];
        NSRange endQ = [rest rangeOfString:@"\""];
        if (endQ.location != NSNotFound)
            return [rest substringToIndex:endQ.location];
    }
    NSRange end = [rest rangeOfCharacterFromSet:seps];
    return (end.location != NSNotFound) ? [rest substringToIndex:end.location] : rest;
}

static NSArray *HorosSplitMultipartDICOM(NSData *data, NSString *boundary)
{
    if (!data.length || !boundary.length)
        return @[];
    NSData *delim = [[NSString stringWithFormat:@"--%@", boundary] dataUsingEncoding:NSASCIIStringEncoding];
    NSData *crlf2 = [@"\r\n\r\n" dataUsingEncoding:NSASCIIStringEncoding];
    NSData *lf2 = [@"\n\n" dataUsingEncoding:NSASCIIStringEncoding];

    NSMutableArray *parts = [NSMutableArray array];
    NSUInteger len = data.length;
    NSRange search = NSMakeRange(0, len);
    NSRange cur = [data rangeOfData:delim options:0 range:search];

    while (cur.location != NSNotFound)
    {
        NSUInteger partStart = NSMaxRange(cur);
        if (partStart + 2 <= len)
        {
            const char *bytes = (const char *)data.bytes;
            if (bytes[partStart] == '-' && bytes[partStart + 1] == '-')
                break; // closing boundary
        }

        NSRange next = [data rangeOfData:delim options:0 range:NSMakeRange(partStart, len - partStart)];
        NSUInteger partEnd = (next.location != NSNotFound) ? next.location : len;
        if (partEnd > partStart)
        {
            NSRange hdrSep = [data rangeOfData:crlf2 options:0 range:NSMakeRange(partStart, partEnd - partStart)];
            if (hdrSep.location == NSNotFound)
                hdrSep = [data rangeOfData:lf2 options:0 range:NSMakeRange(partStart, partEnd - partStart)];

            if (hdrSep.location != NSNotFound)
            {
                NSUInteger bodyStart = NSMaxRange(hdrSep);
                NSUInteger bodyEnd = partEnd;
                const char *bytes = (const char *)data.bytes;
                while (bodyEnd > bodyStart && (bytes[bodyEnd - 1] == '\n' || bytes[bodyEnd - 1] == '\r'))
                    bodyEnd--;
                if (bodyEnd > bodyStart)
                    [parts addObject:[data subdataWithRange:NSMakeRange(bodyStart, bodyEnd - bodyStart)]];
            }
        }
        cur = next;
    }
    return parts;
}

@implementation HorosDicomWebClient

- (id)init
{
    self = [super init];
    if (self)
    {
        _baseURL = [@"http://127.0.0.1:8042/dicom-web" copy];
        _timeout = 30.0;
    }
    return self;
}

- (void)dealloc
{
    [_baseURL release];
    [_username release];
    [_password release];
    [_bearerToken release];
    [super dealloc];
}

+ (HorosDicomWebClient *)clientFromUserDefaults
{
    HorosDicomWebClient *c = [[[HorosDicomWebClient alloc] init] autorelease];
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSString *url = [d stringForKey:kDicomWebBaseURLKey];
    if (url.length) c.baseURL = url;
    c.username = [d stringForKey:kDicomWebUsernameKey] ?: @"";
    c.password = [d stringForKey:kDicomWebPasswordKey] ?: @"";
    c.bearerToken = [d stringForKey:kDicomWebTokenKey] ?: @"";
    return c;
}

- (void)saveToUserDefaults
{
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:self.baseURL ?: @"" forKey:kDicomWebBaseURLKey];
    [d setObject:self.username ?: @"" forKey:kDicomWebUsernameKey];
    [d setObject:self.password ?: @"" forKey:kDicomWebPasswordKey];
    [d setObject:self.bearerToken ?: @"" forKey:kDicomWebTokenKey];
}

- (NSString *)normalizedBaseURL
{
    NSString *s = [self.baseURL stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while ([s hasSuffix:@"/"])
        s = [s substringToIndex:s.length - 1];
    return s;
}

- (NSMutableURLRequest *)requestForPath:(NSString *)path accept:(NSString *)accept
{
    NSString *full = [NSString stringWithFormat:@"%@%@", [self normalizedBaseURL], path];
    NSURL *url = [NSURL URLWithString:full];
    if (!url)
        return nil;
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:self.timeout];
    if (accept.length)
        [req setValue:accept forHTTPHeaderField:@"Accept"];

    if (self.bearerToken.length)
    {
        [req setValue:[NSString stringWithFormat:@"Bearer %@", self.bearerToken] forHTTPHeaderField:@"Authorization"];
    }
    else if (self.username.length)
    {
        NSString *cred = [NSString stringWithFormat:@"%@:%@", self.username, self.password ?: @""];
        NSString *b64 = [[cred dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
        [req setValue:[NSString stringWithFormat:@"Basic %@", b64] forHTTPHeaderField:@"Authorization"];
    }
    return req;
}

- (void)testConnectionWithCompletion:(void (^)(BOOL ok, NSString *message))completion
{
    NSMutableURLRequest *req = [self requestForPath:@"/studies?limit=1" accept:@"application/dicom+json"];
    if (!req)
    {
        if (completion) completion(NO, @"Invalid DICOMweb URL.");
        return;
    }

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        BOOL ok = (!error && http.statusCode >= 200 && http.statusCode < 300);
        NSString *msg = ok
            ? [NSString stringWithFormat:@"Connected (HTTP %ld)", (long)http.statusCode]
            : (error ? error.localizedDescription : [NSString stringWithFormat:@"HTTP %ld", (long)http.statusCode]);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(ok, msg);
        });
    }];
    [task resume];
}

- (void)searchStudiesWithPatientName:(NSString *)patientName
                           patientID:(NSString *)patientID
                            modality:(NSString *)modality
                          completion:(void (^)(NSArray *studies, NSError *error))completion
{
    NSMutableArray *params = [NSMutableArray arrayWithObjects:@"includefield=all", @"limit=100", nil];
    NSCharacterSet *qAllow = [NSCharacterSet URLQueryAllowedCharacterSet];
    if (patientName.length)
    {
        NSString *enc = [[NSString stringWithFormat:@"*%@*", patientName] stringByAddingPercentEncodingWithAllowedCharacters:qAllow];
        [params addObject:[NSString stringWithFormat:@"00100010=%@", enc]];
    }
    if (patientID.length)
    {
        NSString *enc = [patientID stringByAddingPercentEncodingWithAllowedCharacters:qAllow];
        [params addObject:[NSString stringWithFormat:@"00100020=%@", enc]];
    }
    if (modality.length && ![modality isEqualToString:@"All"])
    {
        NSString *enc = [modality stringByAddingPercentEncodingWithAllowedCharacters:qAllow];
        [params addObject:[NSString stringWithFormat:@"00080061=%@", enc]];
    }

    NSString *path = [NSString stringWithFormat:@"/studies?%@", [params componentsJoinedByString:@"&"]];
    NSMutableURLRequest *req = [self requestForPath:path accept:@"application/dicom+json"];
    if (!req)
    {
        NSError *err = [NSError errorWithDomain:@"HorosDicomWeb" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Invalid DICOMweb URL."}];
        if (completion) completion(nil, err);
        return;
    }

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if (error || http.statusCode < 200 || http.statusCode >= 300)
        {
            NSError *outErr = error ?: [NSError errorWithDomain:@"HorosDicomWeb" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"QIDO-RS failed (HTTP %ld)", (long)http.statusCode]}];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, outErr);
            });
            return;
        }

        NSMutableArray *studies = [NSMutableArray array];
        if (data.length > 0 && http.statusCode != 204)
        {
            id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([parsed isKindOfClass:[NSArray class]])
            {
                for (NSDictionary *item in (NSArray *)parsed)
                {
                    if (![item isKindOfClass:[NSDictionary class]]) continue;
                    NSString *uid = HorosDicomJSONString(item, @"0020000D", @"");
                    if (!uid.length) continue;

                    HorosDicomWebStudy *s = [[[HorosDicomWebStudy alloc] init] autorelease];
                    s.studyInstanceUID = uid;
                    s.patientName = HorosDicomJSONString(item, @"00100010", @"Unknown");
                    s.patientID = HorosDicomJSONString(item, @"00100020", @"");
                    s.studyDate = HorosDicomJSONString(item, @"00080020", @"");
                    s.studyDescription = HorosDicomJSONString(item, @"00081030", @"");
                    s.accessionNumber = HorosDicomJSONString(item, @"00080050", @"");
                    s.modalities = HorosDicomJSONStrings(item, @"00080061");
                    s.seriesCount = HorosDicomJSONInteger(item, @"00201206", 0);
                    s.instanceCount = HorosDicomJSONInteger(item, @"00201208", 0);
                    [studies addObject:s];
                }
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(studies, nil);
        });
    }];
    [task resume];
}

- (void)searchSeriesForStudyUID:(NSString *)studyUID
                     completion:(void (^)(NSArray *seriesList, NSError *error))completion
{
    NSString *encStudy = [studyUID stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    NSString *path = [NSString stringWithFormat:@"/studies/%@/series?includefield=all", encStudy];
    NSMutableURLRequest *req = [self requestForPath:path accept:@"application/dicom+json"];
    if (!req)
    {
        if (completion) completion(nil, [NSError errorWithDomain:@"HorosDicomWeb" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Invalid DICOMweb URL."}]);
        return;
    }

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if (error || http.statusCode < 200 || http.statusCode >= 300)
        {
            NSError *outErr = error ?: [NSError errorWithDomain:@"HorosDicomWeb" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"Series query failed (HTTP %ld)", (long)http.statusCode]}];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, outErr);
            });
            return;
        }

        NSMutableArray *list = [NSMutableArray array];
        if (data.length > 0 && http.statusCode != 204)
        {
            id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            if ([parsed isKindOfClass:[NSArray class]])
            {
                for (NSDictionary *item in (NSArray *)parsed)
                {
                    if (![item isKindOfClass:[NSDictionary class]]) continue;
                    NSString *suid = HorosDicomJSONString(item, @"0020000E", @"");
                    if (!suid.length) continue;

                    HorosDicomWebSeries *ser = [[[HorosDicomWebSeries alloc] init] autorelease];
                    ser.studyInstanceUID = studyUID;
                    ser.seriesInstanceUID = suid;
                    ser.modality = HorosDicomJSONString(item, @"00080060", @"OT");
                    ser.seriesDescription = HorosDicomJSONString(item, @"0008103E", @"");
                    ser.seriesNumber = HorosDicomJSONInteger(item, @"00200011", 0);
                    ser.instanceCount = HorosDicomJSONInteger(item, @"00201209", 0);
                    [list addObject:ser];
                }
            }
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(list, nil);
        });
    }];
    [task resume];
}

- (void)retrieveSeriesForStudyUID:(NSString *)studyUID
                        seriesUID:(NSString *)seriesUID
                      toDirectory:(NSString *)directory
                       completion:(void (^)(NSArray *downloadedPaths, NSError *error))completion
{
    NSString *encStudy = [studyUID stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    NSString *encSeries = [seriesUID stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    NSString *path = [NSString stringWithFormat:@"/studies/%@/series/%@", encStudy, encSeries];
    NSMutableURLRequest *req = [self requestForPath:path accept:@"multipart/related; type=\"application/dicom\""];
    if (!req)
    {
        if (completion) completion(nil, [NSError errorWithDomain:@"HorosDicomWeb" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Invalid DICOMweb URL."}]);
        return;
    }

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if (error || http.statusCode < 200 || http.statusCode >= 300 || !data.length)
        {
            NSError *outErr = error ?: [NSError errorWithDomain:@"HorosDicomWeb" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"WADO-RS retrieve failed (HTTP %ld)", (long)http.statusCode]}];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(nil, outErr);
            });
            return;
        }

        [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];

        NSString *contentType = [[http allHeaderFields] objectForKey:@"Content-Type"] ?: [[http allHeaderFields] objectForKey:@"content-type"];
        NSString *boundary = HorosExtractBoundary(contentType);
        NSArray *parts = boundary.length ? HorosSplitMultipartDICOM(data, boundary) : @[data];

        NSMutableArray *paths = [NSMutableArray arrayWithCapacity:parts.count];
        NSUInteger idx = 1;
        for (NSData *part in parts)
        {
            if (part.length < 132)
                continue;
            NSString *filePath = [directory stringByAppendingPathComponent:[NSString stringWithFormat:@"wado_%05lu.dcm", (unsigned long)idx++]];
            if ([part writeToFile:filePath atomically:YES])
                [paths addObject:filePath];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (paths.count)
            {
                if (completion) completion(paths, nil);
            }
            else
            {
                NSError *parseErr = [NSError errorWithDomain:@"HorosDicomWeb" code:2 userInfo:@{NSLocalizedDescriptionKey: @"WADO-RS response contained no DICOM instances."}];
                if (completion) completion(nil, parseErr);
            }
        });
    }];
    [task resume];
}

- (void)storeDICOMFilesAtPaths:(NSArray *)filePaths
                    completion:(void (^)(BOOL success, NSString *summary, NSError *error))completion
{
    if (!filePaths.count)
    {
        if (completion) completion(NO, @"No DICOM files to upload.", nil);
        return;
    }

    NSString *boundary = [NSString stringWithFormat:@"horos-stow-%@", [[NSUUID UUID] UUIDString]];
    NSMutableData *body = [NSMutableData data];
    NSUInteger count = 0;

    for (NSString *path in filePaths)
    {
        NSData *fileData = [NSData dataWithContentsOfFile:path];
        if (!fileData.length)
            continue;
        NSString *header = [NSString stringWithFormat:@"--%@\r\nContent-Type: application/dicom\r\n\r\n", boundary];
        [body appendData:[header dataUsingEncoding:NSASCIIStringEncoding]];
        [body appendData:fileData];
        [body appendData:[@"\r\n" dataUsingEncoding:NSASCIIStringEncoding]];
        count++;
    }
    NSString *closing = [NSString stringWithFormat:@"--%@--\r\n", boundary];
    [body appendData:[closing dataUsingEncoding:NSASCIIStringEncoding]];

    NSMutableURLRequest *req = [self requestForPath:@"/studies" accept:@"application/dicom+json"];
    if (!req || count == 0)
    {
        NSError *err = [NSError errorWithDomain:@"HorosDicomWeb" code:1 userInfo:@{NSLocalizedDescriptionKey: @"Invalid URL or unreadable DICOM files."}];
        if (completion) completion(NO, err.localizedDescription, err);
        return;
    }

    [req setHTTPMethod:@"POST"];
    [req setValue:[NSString stringWithFormat:@"multipart/related; type=\"application/dicom\"; boundary=%@", boundary] forHTTPHeaderField:@"Content-Type"];
    [req setHTTPBody:body];

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        BOOL ok = (!error && (http.statusCode == 200 || http.statusCode == 202));
        NSString *msg = ok
            ? [NSString stringWithFormat:@"Uploaded %lu DICOM instance(s) via STOW-RS.", (unsigned long)count]
            : (error ? error.localizedDescription : [NSString stringWithFormat:@"STOW-RS failed (HTTP %ld)", (long)http.statusCode]);
        NSError *outErr = ok ? nil : (error ?: [NSError errorWithDomain:@"HorosDicomWeb" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: msg}]);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(ok, msg, outErr);
        });
    }];
    [task resume];
}

@end
