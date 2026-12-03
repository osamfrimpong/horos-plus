#ifndef HOROS_ROI_ARCHIVE_H
#define HOROS_ROI_ARCHIVE_H

#import <Foundation/Foundation.h>

static inline NSArray *HorosReadROIArchive(NSData *data, NSString *path, Class expectedItemClass)
{
    id archive = nil;
    @try
    {
        if (data != nil)
            archive = [NSUnarchiver unarchiveObjectWithData:data];
        else if (path != nil)
            archive = [NSUnarchiver unarchiveObjectWithFile:path];
    }
    @catch (NSException *exception)
    {
        NSLog(@"Failed to read ROI archive: %@", exception);
        return nil;
    }
    if (![archive isKindOfClass:[NSArray class]] || expectedItemClass == Nil)
        return nil;
    for (id item in archive)
        if (![item isKindOfClass:expectedItemClass])
            return nil;
    return archive;
}

#endif
