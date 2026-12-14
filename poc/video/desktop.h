#pragma once
#include <CoreVideo/CoreVideo.h>

#include "sampling.h"

void startDesktop(void);
CVPixelBufferRef copyDesktopFrame(CVPixelBufferRef previous, enum Change *change);
void stopDesktop(void);
