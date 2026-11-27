// Narrow, explicit absence responses for APIs that are optional for headless use.
// These are not implementations of macOS graphics or input.
#include <stdint.h>
#include <stdio.h>
#include <stdbool.h>

bool SteamAPI_RestartAppIfNecessary(uint32_t appID) {
    fprintf(stderr, "FACTORIO_PROBE: Steam client unavailable on iPadOS\n");
    return false;
}

bool SteamAPI_Init(void) {
    fprintf(stderr, "FACTORIO_PROBE: Steam initialization unavailable\n");
    return false;
}

// Steamworks 1.58+ init used by Factorio 2.1: report k_ESteamAPIInitResult_NoSteamClient.
int SteamInternal_SteamAPI_Init(const char *versions, char *message) {
    fprintf(stderr, "FACTORIO_PROBE: Steam initialization unavailable\n");
    if (message) snprintf(message, 1024, "Steam is not available on iOS");
    return 2;
}

// macOS accessibility zoom, polled by GlobalContext::nextEvent in 2.1. iOS has no equivalent query.
unsigned char UAZoomEnabled(void) { return 0; }

// OpenCL extension cl_khr_icd: no OpenCL platforms are available on iPadOS.
int32_t clGetPlatformIDs(uint32_t capacity, void **platforms, uint32_t *count) {
    if (count) *count = 0;
    fprintf(stderr, "FACTORIO_PROBE: OpenCL unavailable (CL_PLATFORM_NOT_FOUND_KHR)\n");
    return -1001;
}
