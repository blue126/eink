#pragma once
#include <stdbool.h>
#include <string.h>
#include <stdint.h>

enum Failure { RETRY=1, AMBIGUOUS_DEVICE=10, IDENTITY=11, TRUST=12, ACCESS=13, TABLET=14, BUSY=15, DISPLAY_LAYOUT=16 };
typedef struct {
    uint8_t bus, ports[8];
    int count;
    char serial[65];
} Device;
static inline bool sameUSB(const Device *a,const Device *b) {
    return a->count>0 && a->count==b->count && a->bus==b->bus &&
           !memcmp(a->ports,b->ports,a->count) && a->serial[0] && !strcmp(a->serial,b->serial);
}
static inline bool candidate(uint16_t vendor,uint16_t product,bool *accessory) {
    *accessory=vendor==0x18d1 && (product==0x2d00 || product==0x2d01);
    // RK3288 MTP enumerates as 000f without USB debugging, 0011 with ADB.
    return *accessory || (vendor==0x2207 && (product==0x000f || product==0x0011));
}
typedef struct {
    bool enabled, asleep, inactive, stopping;
    int backoff;
} Supervisor;
static inline bool eligible(Supervisor s,bool child,bool permission) {
    return s.enabled && !s.asleep && !s.inactive && !s.stopping && !child && permission;
}
static inline int retryDelay(Supervisor *s) {
    int delay=s->backoff ? s->backoff : 1;
    s->backoff=delay<8 ? 2*delay : 8;
    return delay;
}

static inline bool approved(const char *digest,const char *device) {
    return digest && strlen(digest)==64 && device && !strcmp(digest,device);
}
static inline int selectCandidate(bool found,uint16_t vendor,uint16_t product,bool *accessory) {
    if(!candidate(vendor,product,accessory)) return 0;
    return found ? AMBIGUOUS_DEVICE : 1;
}
static inline int fragmentLength(size_t left) {
    int chunk=left>16383 ? 16383 : (int)left;
    if(chunk==10 || chunk%512==0) chunk--;
    return chunk;
}
