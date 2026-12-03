#import "../Horos/Sources/ROIArchive.h"

int main(int argc, const char *argv[])
{
    @autoreleasepool
    {
        if (argc != 2)
            return 2;

        NSArray *expected = [NSArray arrayWithObjects:@"one", @"two", nil];
        NSData *encoded = [NSArchiver archivedDataWithRootObject:expected];
        NSString *path = [NSString stringWithUTF8String:argv[1]];
        if (![encoded writeToFile:path atomically:YES])
            return 2;

        if (![HorosReadROIArchive(encoded, nil) isEqualToArray:expected])
            return 1;
        if (![HorosReadROIArchive(nil, path) isEqualToArray:expected])
            return 1;
        if (HorosReadROIArchive(nil, nil) != nil)
            return 1;
        if (HorosReadROIArchive([NSArchiver archivedDataWithRootObject:@"wrong type"], nil) != nil)
            return 1;
        if (HorosReadROIArchive([NSData dataWithBytes:"invalid" length:7], nil) != nil)
            return 1;
    }
    return 0;
}
