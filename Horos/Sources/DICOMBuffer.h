#ifndef HOROS_DICOM_BUFFER_H
#define HOROS_DICOM_BUFFER_H

#include <stddef.h>
#include <stdio.h>
#include <string.h>

// Reject an address that cannot be represented without truncation.
static inline int HorosFormatDICOMPeerAddress(char *destination, size_t capacity,
                                             const char *hostname, unsigned int port)
{
    if (destination == NULL || capacity == 0 || hostname == NULL || hostname[0] == '\0' ||
        port == 0 || port > 65535)
        return 0;

    int length = snprintf(destination, capacity, "%s:%u", hostname, port);
    return length >= 0 && (size_t)length < capacity;
}

// Leave the destination untouched when a filesystem path does not fit.
static inline int HorosCopyDICOMFilePath(char *destination, size_t capacity,
                                        const char *path)
{
    if (destination == NULL || capacity == 0 || path == NULL)
        return 0;

    size_t length = strlen(path);
    if (length >= capacity)
        return 0;

    memcpy(destination, path, length + 1);
    return 1;
}

#endif
