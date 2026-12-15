#pragma once
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#include <stdbool.h>

// FRAME flags: bit 0 is the existing key-frame flag. No change bits for
// test patterns or decoder follow-ups, which must not arm a refresh.
enum Change { SAME=0, CHANGED=2, MINOR=8 };

// Allow a halfway sample only when the reader is dragging. Avoid building
// a queue of obsolete selection positions when the decoder is already busy.
static inline bool sampleDesktop(int64_t tick,bool dragging,int pending) {
    return tick%2==0 || (dragging && pending<2);
}

enum { MAX_ACCESS_UNIT=1024*1024 };

static inline enum Change compareBGRA(const uint8_t *before, size_t oldStride,
                                    const uint8_t *after, size_t stride,
                                    size_t width, size_t height) {
    size_t changed=0;
    for(size_t y=0;y<height;y++) {
        const uint8_t *a=before+y*oldStride, *b=after+y*stride;
        if(!memcmp(a,b,width*4)) continue;
        // Pointer and menu clock updates should not refresh the whole reading area.
        for(size_t x=0;x<width;x++)
            if(memcmp(a+4*x,b+4*x,4) && ++changed*200>=width*height) return CHANGED;
    }
    return changed ? MINOR : SAME;
}

static inline bool regalEnabled(bool desktop,const char *mode) {
    return desktop && mode && !strcmp(mode,"regal");
}

static inline uint8_t frameFlags(bool key,bool refresh,enum Change change) {
    return key | (refresh ? change : SAME);
}

enum Action { SKIP, SUPPRESS, FOLLOW_UP, CONTENT, WAIT_ACK, DONE, ACK_TIMEOUT, NOP };
typedef struct {
    int skipped, suppressed, followUps, consecutive, nops;
    double lastWrite;
} Sampling;

static inline enum Action sampleAction(Sampling *s, int pending, bool late,
                                       enum Change change, bool draining,
                                       double now, double oldest) {
    if(pending && now>=oldest+4) return ACK_TIMEOUT;
    if(draining && !pending) return DONE;
    if(pending>=4 || (!draining && late)) {
        if(draining) return WAIT_ACK;
        s->skipped++;
        return SKIP;
    }
    if(!draining && change!=SAME) { s->consecutive=0; return CONTENT; }
    // Bound duplicates per unchanged image, even if ACKs trail by one forever.
    if(pending && now>=s->lastWrite+.2 && s->consecutive<3) {
        s->consecutive++;
        s->followUps++;
        return FOLLOW_UP;
    }
    if(draining) return WAIT_ACK;
    s->suppressed++;
    if(!pending && now>=s->lastWrite+1) { s->nops++; return NOP; }
    return SUPPRESS;
}
