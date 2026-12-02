//
//  HorosHangingProtocols.m
//  Horos
//
//  Rule-based Hanging Protocols engine and X-ray/modality WL/WW presets.
//

#import "HorosHangingProtocols.h"
#import "ViewerController.h"
#import "DCMView.h"
#import "DCMPix.h"
#import "DicomStudy.h"
#import "DicomSeries.h"
#import "DicomImage.h"

static NSString * const kHorosHangingProtocolsEnabledKey = @"HorosHangingProtocolsEnabled";

@implementation HorosHangingProtocolRule

- (void)dealloc
{
    [_ruleID release];
    [_name release];
    [_requiredModalities release];
    [_studyDescriptionIncludes release];
    [_preferredLayout release];
    [_windowPresetName release];
    [super dealloc];
}

@end

@implementation HorosHangingProtocols

+ (BOOL)isEnabled
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:kHorosHangingProtocolsEnabledKey] == nil)
        return YES;
    return [defaults boolForKey:kHorosHangingProtocolsEnabledKey];
}

+ (void)setEnabled:(BOOL)enabled
{
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:kHorosHangingProtocolsEnabledKey];
}

+ (void)ensureDefaultPresetsRegistered
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary *existing = [defaults dictionaryForKey:@"WLWW3"];
    NSMutableDictionary *mutable = existing ? [NSMutableDictionary dictionaryWithDictionary:existing] : [NSMutableDictionary dictionary];
    BOOL changed = NO;

    NSDictionary *additions = @{
        @"X-ray - 8-bit": @[@(128.0f), @(256.0f)],
        @"Mammography":   @[@(2048.0f), @(4096.0f)],
        @"Fluoroscopy":   @[@(0.0f), @(2048.0f)],
    };

    for (NSString *key in additions)
    {
        if ([mutable objectForKey:key] == nil)
        {
            [mutable setObject:[additions objectForKey:key] forKey:key];
            changed = YES;
        }
    }

    if (changed)
        [defaults setObject:mutable forKey:@"WLWW3"];
}

static HorosHangingProtocolRule *HorosMakeRule(NSString *ruleID,
                                               NSString *name,
                                               NSInteger priority,
                                               NSArray *modalities,
                                               NSArray *descIncludes,
                                               NSUInteger minSeries,
                                               BOOL requires8Bit,
                                               NSString *layout,
                                               BOOL hasWL,
                                               float wl,
                                               float ww,
                                               NSString *presetName)
{
    HorosHangingProtocolRule *r = [[[HorosHangingProtocolRule alloc] init] autorelease];
    r.ruleID = ruleID;
    r.name = name;
    r.priority = priority;
    r.requiredModalities = modalities;
    r.studyDescriptionIncludes = descIncludes;
    r.minimumSeries = minSeries;
    r.requires8Bit = requires8Bit;
    r.preferredLayout = layout;
    r.hasWindowLevel = hasWL;
    r.windowCenter = wl;
    r.windowWidth = ww;
    r.windowPresetName = presetName;
    return r;
}

+ (NSArray *)defaultProtocols
{
    return @[
        HorosMakeRule(@"pet-ct-fusion", @"PET/CT Fusion", 100, @[@"CT", @"PT"], nil, 2, NO, @"fusion", YES, 40.0f, 400.0f, @"CT - Abdomen"),
        HorosMakeRule(@"ct-chest-mpr", @"CT Chest", 90, @[@"CT"], @[@"CHEST", @"THORAX", @"LUNG"], 0, NO, @"mpr", YES, -600.0f, 1500.0f, @"CT - Pulmonary"),
        HorosMakeRule(@"mr-brain-stack", @"MR Brain", 85, @[@"MR"], @[@"BRAIN", @"HEAD", @"NEURO"], 0, NO, @"1x1", NO, 0.0f, 0.0f, nil),
        HorosMakeRule(@"mammography-bilateral", @"Mammography", 80, @[@"MG"], nil, 0, NO, @"1x2", YES, 2048.0f, 4096.0f, @"Mammography"),
        HorosMakeRule(@"xray-8bit", @"X-ray 8-bit", 78, @[@"CR", @"DX"], nil, 0, YES, @"1x1", YES, 128.0f, 256.0f, @"X-ray - 8-bit"),
        HorosMakeRule(@"xr-chest", @"XR Chest", 75, @[@"CR", @"DX"], @[@"CHEST", @"THORAX", @"PA"], 0, NO, @"1x1", NO, 0.0f, 0.0f, nil),
        HorosMakeRule(@"ultrasound-default", @"Ultrasound", 70, @[@"US"], nil, 0, NO, @"1x1", NO, 0.0f, 0.0f, nil),
        HorosMakeRule(@"fluoroscopy-default", @"Fluoroscopy", 65, @[@"RF", @"XA"], nil, 0, NO, @"1x1", YES, 0.0f, 2048.0f, @"Fluoroscopy"),
        HorosMakeRule(@"ct-default", @"CT Soft Tissue", 50, @[@"CT"], nil, 0, NO, @"1x1", YES, 40.0f, 400.0f, @"CT - Abdomen"),
        HorosMakeRule(@"default-stack", @"Default Stack", 0, nil, nil, 0, NO, @"1x1", NO, 0.0f, 0.0f, nil),
    ];
}

+ (HorosHangingProtocolRule *)selectProtocolForModalities:(NSArray *)modalities
                                         studyDescription:(NSString *)studyDescription
                                              seriesCount:(NSUInteger)seriesCount
                                                   is8Bit:(BOOL)is8Bit
{
    NSMutableSet *modSet = [NSMutableSet set];
    for (NSString *m in modalities)
    {
        if ([m isKindOfClass:[NSString class]] && m.length)
            [modSet addObject:[m uppercaseString]];
    }
    NSString *upperDesc = studyDescription ? [studyDescription uppercaseString] : @"";

    NSArray *sorted = [[self defaultProtocols] sortedArrayUsingComparator:^NSComparisonResult(HorosHangingProtocolRule *a, HorosHangingProtocolRule *b) {
        if (a.priority > b.priority) return NSOrderedAscending;
        if (a.priority < b.priority) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    for (HorosHangingProtocolRule *rule in sorted)
    {
        if (rule.requires8Bit && !is8Bit)
            continue;

        if (rule.requiredModalities.count > 0)
        {
            BOOL modalityOK = NO;
            if (rule.requiredModalities.count > 1 && [rule.ruleID isEqualToString:@"pet-ct-fusion"])
            {
                // PET/CT requires both CT and PT
                modalityOK = YES;
                for (NSString *req in rule.requiredModalities)
                {
                    if (![modSet containsObject:[req uppercaseString]])
                    {
                        modalityOK = NO;
                        break;
                    }
                }
            }
            else
            {
                // Single-modality or CR/DX alternatives
                for (NSString *req in rule.requiredModalities)
                {
                    if ([modSet containsObject:[req uppercaseString]])
                    {
                        modalityOK = YES;
                        break;
                    }
                }
            }
            if (!modalityOK)
                continue;
        }

        if (rule.studyDescriptionIncludes.count > 0)
        {
            BOOL descMatch = NO;
            for (NSString *needle in rule.studyDescriptionIncludes)
            {
                if ([upperDesc rangeOfString:[needle uppercaseString]].location != NSNotFound)
                {
                    descMatch = YES;
                    break;
                }
            }
            if (!descMatch)
                continue;
        }

        if (rule.minimumSeries > 0 && seriesCount < rule.minimumSeries)
            continue;

        return rule;
    }

    return [sorted lastObject];
}

+ (HorosHangingProtocolRule *)applyBestProtocolToViewer:(ViewerController *)viewer
{
    if (!viewer)
        return nil;

    [self ensureDefaultPresetsRegistered];

    DCMView *view = [viewer imageView];
    DCMPix *pix = [view curDCM];
    if (!pix)
        return nil;

    NSMutableArray *modalities = [NSMutableArray array];
    NSString *studyDesc = @"";
    NSUInteger seriesCount = 1;

    DicomStudy *study = [viewer currentStudy];
    if (study)
    {
        if (study.modality.length)
            [modalities addObjectsFromArray:[study.modality componentsSeparatedByString:@"\\"]];
        if (study.studyName.length)
            studyDesc = study.studyName;
        seriesCount = MAX((NSUInteger)1, [study.series count]);
    }
    DicomSeries *series = [viewer currentSeries];
    if (series.modality.length)
        [modalities addObject:series.modality];
    if (!studyDesc.length && series.name.length)
        studyDesc = series.name;
    if (!modalities.count && pix.modalityString.length)
        [modalities addObject:pix.modalityString];

    BOOL is8Bit = (!pix.isRGB && pix.minValueOfSeries >= 0.0f && pix.maxValueOfSeries <= 255.0f);

    HorosHangingProtocolRule *rule = [self selectProtocolForModalities:modalities
                                                      studyDescription:studyDesc
                                                           seriesCount:seriesCount
                                                                is8Bit:is8Bit];
    if (!rule)
        return nil;

    if (rule.hasWindowLevel && !pix.isRGB)
    {
        if (is8Bit && [rule.ruleID isEqualToString:@"xray-8bit"])
        {
            float minV = pix.minValueOfSeries;
            float maxV = pix.maxValueOfSeries;
            float ww = (maxV > minV) ? (maxV - minV) : rule.windowWidth;
            float wl = (maxV > minV) ? ((minV + maxV) * 0.5f) : rule.windowCenter;
            [viewer setWL:wl WW:ww];
        }
        else
        {
            [viewer setWL:rule.windowCenter WW:rule.windowWidth];
        }
    }

    return rule;
}

@end
