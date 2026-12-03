#include "../Horos/Sources/DICOMBuffer.h"

#include <assert.h>
#include <string.h>

int main(void)
{
    char address[271];
    assert(HorosFormatDICOMPeerAddress(address, sizeof(address), "pacs", 104));
    assert(strcmp(address, "pacs:104") == 0);

    char longestHost[268];
    memset(longestHost, 'a', 266);
    longestHost[266] = '\0';
    assert(HorosFormatDICOMPeerAddress(address, sizeof(address), longestHost, 104));
    longestHost[266] = 'a';
    longestHost[267] = '\0';
    assert(!HorosFormatDICOMPeerAddress(address, sizeof(address), longestHost, 104));
    assert(!HorosFormatDICOMPeerAddress(address, sizeof(address), "", 104));
    assert(!HorosFormatDICOMPeerAddress(address, sizeof(address), "pacs", 0));
    assert(!HorosFormatDICOMPeerAddress(address, sizeof(address), "pacs", 65536));

    char path[6] = "xxxxx";
    assert(HorosCopyDICOMFilePath(path, sizeof(path), "a.dcm"));
    assert(strcmp(path, "a.dcm") == 0);
    assert(!HorosCopyDICOMFilePath(path, sizeof(path), "ab.dcm"));
    assert(strcmp(path, "a.dcm") == 0);
    assert(!HorosCopyDICOMFilePath(path, 0, ""));
    assert(!HorosCopyDICOMFilePath(path, sizeof(path), NULL));
    return 0;
}
