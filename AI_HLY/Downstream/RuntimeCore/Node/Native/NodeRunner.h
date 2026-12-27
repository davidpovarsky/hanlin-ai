#ifndef HanlinNodeRunner_h
#define HanlinNodeRunner_h

#ifdef __cplusplus
extern "C" {
#endif

/// HanlinNodeStart's result when the process has too little address space for Node.
/// Nothing has started then, and a later call may try again.
enum { HanlinNodeStartAddressSpaceUnavailable = -4 };

int HanlinNodeStart(const char *argumentsJSON);
int HanlinNodeDidExit(void);

#ifdef __cplusplus
}
#endif

#endif
